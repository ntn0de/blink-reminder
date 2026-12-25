using System;
using System.IO;
using System.Text.Json;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Threading;
using BlinkReminder;
using BlinkReminder.Core;
using Forms = System.Windows.Forms;

internal static class Program
{
    [STAThread]
    private static int Main()
    {
        Forms.Application.SetHighDpiMode(Forms.HighDpiMode.PerMonitorV2);
        var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        try
        {
            var sprites = Directory.GetFiles(Path.Combine(AppContext.BaseDirectory, "Sprites"), "*.png");
            Assert(sprites.Length == 70, "All shared sprites copied to output");
            foreach (var sprite in sprites)
                Assert(new System.Windows.Media.Imaging.BitmapImage(new Uri(sprite)).PixelWidth > 0, "Decode " + sprite);
            using var quotes = JsonDocument.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "quotes.json")));
            foreach (var language in new[] { "english", "hindi", "nepali" })
                Assert(quotes.RootElement.GetProperty(language).GetArrayLength() > 0, "Bundled quotes: " + language);
            using (var icon = WindowsIntegration.CreateTrayIcon())
            using (var bitmap = icon.ToBitmap())
                Assert(icon.Handle != IntPtr.Zero && bitmap.Width == 32 && bitmap.Height == 32, "Usable tray icon");
            var preview = new CharacterPreview("cat", TimeSpan.FromSeconds(2));
            var previewClosed = false;
            preview.Closed += (_, _) => previewClosed = true;
            try
            {
                preview.Show();
                Assert(preview.IsVisible, "Preview shown");
                Pump();
                var previewHandle = new WindowInteropHelper(preview).Handle;
                Assert(GetWindowRect(previewHandle, out var initial), "Preview bounds");
                var dpi = System.Windows.Media.VisualTreeHelper.GetDpi(preview);
                Assert(initial.Right - initial.Left <= Math.Ceiling(48 * dpi.DpiScaleX) && initial.Bottom - initial.Top <= Math.Ceiling(36 * dpi.DpiScaleY), "Small taskbar sprite");
                var screen = Forms.Screen.PrimaryScreen!;
                if (screen.Bounds.Bottom - screen.WorkingArea.Bottom >= initial.Bottom - initial.Top)
                    Assert(initial.Top >= screen.WorkingArea.Bottom && initial.Bottom <= screen.Bounds.Bottom, "Character walks inside the taskbar");
                var styles = GetWindowLong(previewHandle, -20);
                Assert((styles & 0x08000020) == 0x08000020, "Preview is click-through and does not activate");
                PumpUntil(() => !previewClosed && GetWindowRect(previewHandle, out var current) && current.Left > initial.Left);
                PumpUntil(() => previewClosed);
                Assert(!preview.IsVisible, "Preview automatically closed");
            }
            finally { if (!previewClosed) preview.Close(); }
            foreach (var screen in Forms.Screen.AllScreens) TestOverlay(screen);
            TestCompletion(Forms.Screen.PrimaryScreen!);
            Console.WriteLine("PASS: tray icon, small walking click-through preview, monitor bounds, strict close, skip, completion cleanup");
            return 0;
        }
        catch (Exception ex) { Console.Error.WriteLine(ex); return 1; }
        finally { app.Shutdown(); }
    }

    private static void TestOverlay(Forms.Screen screen)
    {
        var settings = new Settings { StrictMode = true, MaxSkipsPerHour = 1 };
        var schedule = new Schedule(settings, DateTimeOffset.UtcNow);
        schedule.StartBreak(DateTimeOffset.UtcNow);
        var requests = 0;
        var closed = false;
        Overlay? overlay = null;
        overlay = new Overlay(screen, DateTimeOffset.UtcNow, () => schedule.CanSkip(DateTimeOffset.UtcNow), () =>
        {
            requests++;
            if (schedule.Skip(DateTimeOffset.UtcNow)) overlay!.Finish();
        }, () => { overlay!.Finish(); schedule.EndBreak(); }, "Smoke test", () => "Strict Mode On");
        overlay.Closed += (_, _) => closed = true;
        try
        {
            overlay.Show();
            Pump();
            Assert(GetWindowRect(new WindowInteropHelper(overlay).Handle, out var rect), "GetWindowRect");
            var bounds = screen.Bounds;
            Assert(rect.Left == bounds.Left && rect.Top == bounds.Top && rect.Right == bounds.Right && rect.Bottom == bounds.Bottom,
                "Overlay covers " + screen.DeviceName);
            overlay.Close();
            Pump();
            Assert(requests == 1 && !closed && overlay.IsVisible && schedule.BreakStarted is not null, "Strict mode refuses user close");
            settings.StrictMode = false;
            overlay.Close();
            Pump();
            Assert(requests == 2 && closed && !overlay.IsVisible && schedule.BreakStarted is null, "Allowed skip closes through callback");
            schedule.StartBreak(DateTimeOffset.UtcNow);
            Assert(!schedule.CanSkip(DateTimeOffset.UtcNow), "Skip charged to real schedule");
        }
        finally { if (!closed) overlay.Finish(); schedule.EndBreak(); }
    }

    private static void TestCompletion(Forms.Screen screen)
    {
        var completed = 0;
        var closed = false;
        Overlay? overlay = null;
        overlay = new Overlay(screen, DateTimeOffset.UtcNow.AddSeconds(-21), () => false,
            () => throw new Exception("Finish must not request skip"), () => { completed++; overlay!.Finish(); }, "Cleanup test", () => "Strict Mode On");
        overlay.Closed += (_, _) => closed = true;
        try
        {
            overlay.Show();
            PumpUntil(() => closed);
            var settled = DateTime.UtcNow.AddMilliseconds(350);
            PumpUntil(() => DateTime.UtcNow >= settled);
            Assert(completed == 1 && !overlay.IsVisible, "Finish closes and stops completion timer");
        }
        finally { if (!closed) overlay.Finish(); }
    }

    private static void Pump() => Dispatcher.CurrentDispatcher.Invoke(() => { }, DispatcherPriority.ApplicationIdle);
    private static void PumpUntil(Func<bool> done)
    {
        var deadline = DateTime.UtcNow.AddSeconds(5);
        var frame = new DispatcherFrame();
        var timer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(10) };
        timer.Tick += (_, _) => { if (done() || DateTime.UtcNow >= deadline) frame.Continue = false; };
        timer.Start();
        try { Dispatcher.PushFrame(frame); }
        finally { timer.Stop(); }
        Assert(done(), "Timed out waiting for desktop event");
    }
    private static void Assert(bool condition, string message) { if (!condition) throw new Exception(message); }
    [StructLayout(LayoutKind.Sequential)]
    private struct Rect { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll", EntryPoint = "GetWindowLongW")]
    private static extern int GetWindowLong(IntPtr window, int index);
    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GetWindowRect(IntPtr window, out Rect rect);
}
