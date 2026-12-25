using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Threading;
using System.Windows;
using System.Windows.Threading;
using BlinkReminder.Core;
using Microsoft.Win32;
using Forms = System.Windows.Forms;

namespace BlinkReminder;

internal sealed class Program : Application
{
    private readonly string settingsPath = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "BlinkReminder", "settings.json");
    private Settings settings = new();
    private Schedule schedule = null!;
    private Forms.NotifyIcon tray = null!;
    private readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromSeconds(1) };
    private readonly List<Overlay> overlays = [];
    private CharacterPreview? preview;
    private DateTimeOffset? warnedDeadline;
    private DateTimeOffset lastCameraCheck;
    private bool settingsWritable = true;
    private bool cameraErrorReported;
    private bool locked;
    private bool sleeping;
    private Dictionary<string, string[]> quotes = [];
    private Forms.ToolStripMenuItem status = null!;

    [STAThread]
    public static void Main()
    {
        using var instance = new Mutex(true, @"Local\BlinkReminder.Windows", out var created);
        if (!created) return;
        var app = new Program { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        app.Run();
    }
    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        try { settings = SettingsFile.Load(settingsPath); }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or JsonException or InvalidDataException)
        {
            settingsWritable = false;
            Error("Cannot load settings. The existing file is preserved; changes will not be saved this session. Repair or move " + settingsPath + " and restart.\n" + ex.Message);
        }
        schedule = new Schedule(settings, DateTimeOffset.UtcNow);
        try { quotes = JsonSerializer.Deserialize<Dictionary<string, string[]>>(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "quotes.json"))) ?? []; }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or JsonException) { Error("Cannot load quotes; using the default reminder.\n" + ex.Message); }
        tray = new Forms.NotifyIcon { Icon = WindowsIntegration.CreateTrayIcon(), Visible = true, Text = "Blink Reminder" };
        tray.DoubleClick += (_, _) => ShowBreak();
        BuildMenu();
        if (settings.FirstRun && settingsWritable)
        {
            try { WindowsIntegration.LaunchAtLogin = true; settings.FirstRun = false; Save(); }
            catch (Exception ex) { Error("Could not enable launch at login.\n" + ex.Message); }
        }
        SystemEvents.PowerModeChanged += PowerChanged;
        SystemEvents.SessionSwitch += SessionChanged;
        timer.Tick += (_, _) => Tick(); timer.Start(); Tick();
    }
    private static void Error(string message) => MessageBox.Show(message, "Blink Reminder", MessageBoxButton.OK, MessageBoxImage.Warning);
    private void Save()
    {
        if (!settingsWritable) return;
        try { SettingsFile.Save(settingsPath, settings); }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { Error("Could not save settings.\n" + ex.Message); }
    }
    private Forms.ToolStripMenuItem Item(string title, Action action, bool? check = null)
    {
        var item = new Forms.ToolStripMenuItem(title) { Checked = check ?? false };
        item.Click += (_, _) => { action(); if (schedule.Paused) { ClosePreview(); CloseBreak(); } Save(); BuildMenu(); };
        return item;
    }
    private void BuildMenu()
    {
        var old = tray.ContextMenuStrip;
        var menu = new Forms.ContextMenuStrip();
        menu.Items.Add(new Forms.ToolStripMenuItem($"Blink Reminder v{typeof(Program).Assembly.GetName().Version?.ToString(3)}") { Enabled = false });
        status = new Forms.ToolStripMenuItem("Status") { Enabled = false }; menu.Items.Add(status);
        menu.Items.Add(Item("Launch at login", () =>
        {
            try { WindowsIntegration.LaunchAtLogin = !WindowsIntegration.LaunchAtLogin; }
            catch (Exception ex) { Error("Could not update launch at login.\n" + ex.Message); }
        }, LoginEnabled()));
        var intervals = new Forms.ToolStripMenuItem("Interval");
        foreach (var seconds in new[] { 1200, 600, 300, 60, 10 })
            intervals.DropDownItems.Add(Item(seconds >= 300 ? $"{seconds / 60} minutes" : $"{seconds} seconds (test)", () => { settings.IntervalSeconds = seconds; ClosePreview(); schedule.Reset(DateTimeOffset.UtcNow); }, settings.IntervalSeconds == seconds));
        menu.Items.Add(intervals);
        menu.Items.Add(Item(schedule.ManualPause ? "Resume" : "Pause", () => { if (schedule.ManualPause) schedule.Resume(DateTimeOffset.UtcNow); else schedule.Pause(DateTimeOffset.UtcNow); }));
        var pause = new Forms.ToolStripMenuItem("Pause for");
        foreach (var minutes in new[] { 15, 30, 60 }) pause.DropDownItems.Add(Item($"{minutes} minutes", () => schedule.Pause(DateTimeOffset.UtcNow, TimeSpan.FromMinutes(minutes))));
        menu.Items.Add(pause);
        menu.Items.Add(Item("Use screen overlay", () => settings.UseOverlay = !settings.UseOverlay, settings.UseOverlay));
        menu.Items.Add(Item("Strict mode", () => settings.StrictMode = !settings.StrictMode, settings.StrictMode));
        var skips = new Forms.ToolStripMenuItem("Max skips / hour");
        foreach (var count in new[] { 0, 1, 3, 5, -1 }) skips.DropDownItems.Add(Item(count == -1 ? "Unlimited" : count.ToString(), () => settings.MaxSkipsPerHour = count, settings.MaxSkipsPerHour == count));
        menu.Items.Add(skips);
        menu.Items.Add(Item("Motivational quotes", () => settings.Motivation = !settings.Motivation, settings.Motivation));
        var languages = new Forms.ToolStripMenuItem("Quote languages");
        languages.DropDownItems.Add(Item("English", () => settings.English = !settings.English, settings.English));
        languages.DropDownItems.Add(Item("Hindi", () => settings.Hindi = !settings.Hindi, settings.Hindi));
        languages.DropDownItems.Add(Item("Nepali", () => settings.Nepali = !settings.Nepali, settings.Nepali));
        menu.Items.Add(languages);
        var characters = new Forms.ToolStripMenuItem("Tray character");
        foreach (var character in new[] { "off", "random", "cat", "frog", "fox" })
            characters.DropDownItems.Add(Item(character == "off" ? "Off" : character, () => { settings.Character = character; ClosePreview(); warnedDeadline = null; }, settings.Character == character));
        var characterPreview = Item("Preview (60 seconds)", () => ShowPreview(TimeSpan.FromSeconds(60)));
        characterPreview.Enabled = settings.Character != "off";
        characters.DropDownItems.Add(characterPreview); menu.Items.Add(characters);
        menu.Items.Add(Item("Camera auto-pause (experimental)", () => { settings.CameraAutoPause = !settings.CameraAutoPause; schedule.SetCamera(false, DateTimeOffset.UtcNow); }, settings.CameraAutoPause));
        menu.Items.Add(Item("Take break now", ShowBreak));
        menu.Items.Add(new Forms.ToolStripMenuItem("Quit", null, (_, _) => Shutdown()));
        tray.ContextMenuStrip = menu; old?.Dispose(); UpdateStatus();
    }
    private bool LoginEnabled()
    {
        try { return WindowsIntegration.LaunchAtLogin; }
        catch (Exception ex) when (ex is System.Security.SecurityException or UnauthorizedAccessException or IOException) { return false; }
    }
    private void Tick()
    {
        var now = DateTimeOffset.UtcNow;
        if (now - lastCameraCheck >= TimeSpan.FromSeconds(2))
        {
            lastCameraCheck = now;
            try { schedule.SetCamera(settings.CameraAutoPause && WindowsIntegration.CameraInUse(), now); }
            catch (Exception ex) when (ex is System.Security.SecurityException or UnauthorizedAccessException or IOException)
            {
                schedule.SetCamera(false, now);
                if (!cameraErrorReported) { cameraErrorReported = true; tray.ShowBalloonTip(5000, "Camera monitoring unavailable", ex.Message, Forms.ToolTipIcon.Warning); }
            }
        }
        var wasManual = schedule.ManualPause;
        if (schedule.Tick(now)) ShowBreak();
        if (wasManual != schedule.ManualPause) BuildMenu();
        if (schedule.Paused) { ClosePreview(); CloseBreak(); }
        if (!schedule.Paused && overlays.Count == 0 && schedule.NextBreak is { } deadline && deadline - now <= TimeSpan.FromSeconds(Math.Min(60, settings.IntervalSeconds)) && warnedDeadline != deadline)
        {
            warnedDeadline = deadline; ShowPreview(deadline - now);
        }
        UpdateStatus();
    }
    private void UpdateStatus()
    {
        var now = DateTimeOffset.UtcNow;
        var text = schedule.Suspended ? "Suspended" : schedule.ManualPause ? (schedule.PauseUntil is { } until ? $"Paused until {until.LocalDateTime:t}" : "Paused") : schedule.CameraPause ? "Paused: camera (experimental)" : overlays.Count > 0 ? "Rest your eyes" : $"Next break in {TimeSpan.FromSeconds(Math.Max(0, Math.Ceiling(((schedule.NextBreak ?? now) - now).TotalSeconds))):mm\\:ss}";
        status.Text = text;
        var tooltip = "Blink Reminder — " + text;
        tray.Text = tooltip[..Math.Min(63, tooltip.Length)];
    }
    private string Quote()
    {
        if (!settings.Motivation) return "";
        var pool = new List<string>();
        foreach (var (language, enabled) in new[] { ("english", settings.English), ("hindi", settings.Hindi), ("nepali", settings.Nepali) })
            if (enabled && quotes.TryGetValue(language, out var values) && values is not null) pool.AddRange(values.Where(v => !string.IsNullOrWhiteSpace(v)));
        if (pool.Count == 0 && quotes.TryGetValue("english", out var english) && english is not null) pool.AddRange(english.Where(v => !string.IsNullOrWhiteSpace(v)));
        return pool.Count == 0 ? "Look at something 20 feet away." : pool[Random.Shared.Next(pool.Count)];
    }
    private void ShowBreak()
    {
        if (overlays.Count != 0 || schedule.Paused) return;
        ClosePreview();
        var quote = Quote();
        if (!settings.UseOverlay)
        {
            tray.ShowBalloonTip(20000, "Rest Your Eyes", "Look at something 20 feet away for 20 seconds. " + quote, Forms.ToolTipIcon.Info);
            return;
        }
        var start = DateTimeOffset.UtcNow; schedule.StartBreak(start);
        foreach (var screen in Forms.Screen.AllScreens)
        {
            var overlay = new Overlay(screen, start, () => schedule.CanSkip(DateTimeOffset.UtcNow), () =>
            {
                if (schedule.Skip(DateTimeOffset.UtcNow)) CloseBreak();
            }, CloseBreak, quote, () => settings.StrictMode ? "Strict Mode On" : "Skip Limit Reached");
            overlays.Add(overlay); overlay.Show();
        }
    }
    private void CloseBreak()
    {
        foreach (var overlay in overlays.ToArray()) overlay.Finish();
        overlays.Clear(); schedule.EndBreak();
    }
    private void ShowPreview(TimeSpan duration)
    {
        if (settings.Character == "off" || schedule.Paused || overlays.Count != 0 || duration <= TimeSpan.Zero) return;
        ClosePreview(); preview = new CharacterPreview(settings.Character, duration); preview.Show();
    }
    private void ClosePreview() { preview?.Close(); preview = null; }
    private void PowerChanged(object sender, PowerModeChangedEventArgs e) => Dispatcher.BeginInvoke(() =>
    {
        if (e.Mode == PowerModes.Suspend) sleeping = true;
        else if (e.Mode == PowerModes.Resume) sleeping = false;
        else return;
        ApplySuspension();
    });
    private void SessionChanged(object sender, SessionSwitchEventArgs e) => Dispatcher.BeginInvoke(() =>
    {
        if (e.Reason == SessionSwitchReason.SessionLock) locked = true;
        else if (e.Reason == SessionSwitchReason.SessionUnlock) locked = false;
        else return;
        ApplySuspension();
    });
    private void ApplySuspension()
    {
        ClosePreview(); CloseBreak(); schedule.SetSuspended(locked || sleeping, DateTimeOffset.UtcNow);
    }
    protected override void OnExit(ExitEventArgs e)
    {
        timer.Stop(); SystemEvents.PowerModeChanged -= PowerChanged; SystemEvents.SessionSwitch -= SessionChanged;
        ClosePreview(); CloseBreak(); tray.Visible = false;
        var icon = tray.Icon; tray.Dispose(); icon?.Dispose(); base.OnExit(e);
    }
}
