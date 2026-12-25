using System;
using System.Drawing;
using System.Runtime.InteropServices;
using Microsoft.Win32;

namespace BlinkReminder;

internal static class WindowsIntegration
{
    public static Icon CreateTrayIcon()
    {
        using var bitmap = new Bitmap(32, 32);
        using var graphics = Graphics.FromImage(bitmap);
        graphics.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
        foreach (var x in new[] { 1, 17 })
        {
            graphics.FillEllipse(Brushes.White, x, 7, 14, 18);
            graphics.DrawEllipse(Pens.DimGray, x, 7, 14, 18);
            graphics.FillEllipse(Brushes.Black, x + 5, 11, 5, 10);
        }
        var handle = bitmap.GetHicon();
        try { using var icon = Icon.FromHandle(handle); return (Icon)icon.Clone(); }
        finally { DestroyIcon(handle); }
    }
    [DllImport("user32.dll")] private static extern bool DestroyIcon(IntPtr icon);

    private const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    public static bool LaunchAtLogin
    {
        get { using var key = Registry.CurrentUser.OpenSubKey(RunKey); return key?.GetValue("BlinkReminder") is string; }
        set
        {
            using var key = Registry.CurrentUser.CreateSubKey(RunKey);
            if (value) key.SetValue("BlinkReminder", "\"" + Environment.ProcessPath + "\"");
            else key.DeleteValue("BlinkReminder", false);
        }
    }
    // ConsentStore is undocumented and incomplete; never opens or activates a camera.
    public static bool CameraInUse()
    {
        using var root = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\webcam");
        return root is not null && Active(root);
    }
    private static bool Active(RegistryKey key)
    {
        if (key.GetValue("LastUsedTimeStart") is long start && start > 0 &&
            key.GetValue("LastUsedTimeStop") is long stop && stop == 0) return true;
        foreach (var name in key.GetSubKeyNames())
        {
            using var child = key.OpenSubKey(name);
            if (child is not null && Active(child)) return true;
        }
        return false;
    }
}
