using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows.Interop;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Forms = System.Windows.Forms;

namespace BlinkReminder;

internal sealed class CharacterPreview : Window
{
    private readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromMilliseconds(33) };
    public CharacterPreview(string character, TimeSpan duration)
    {
        if (character == "random") character = new[] { "cat", "frog", "fox" }[Random.Shared.Next(3)];
        var folder = Path.Combine(AppContext.BaseDirectory, "Sprites");
        var paths = Directory.Exists(folder) ? Directory.GetFiles(folder, character + "_right_*.png").OrderBy(p => p).ToArray() : [];
        var frames = paths.Select(path => new BitmapImage(new Uri(path))).ToArray();
        Width = 48; Height = 36; WindowStyle = WindowStyle.None; ResizeMode = ResizeMode.NoResize;
        AllowsTransparency = true; Background = Brushes.Transparent; Topmost = true; ShowActivated = false; ShowInTaskbar = false;
        IsHitTestVisible = false;
        var image = new Image { Stretch = Stretch.Uniform };
        RenderOptions.SetBitmapScalingMode(image, BitmapScalingMode.NearestNeighbor);
        if (frames.Length > 0) image.Source = frames[0];
        Content = frames.Length > 0 ? image : new TextBlock { Text = character, Foreground = Brushes.DeepSkyBlue, FontSize = 14 };
        var elapsed = new Stopwatch();
        var handle = IntPtr.Zero;
        var startX = 0;
        var endX = 0;
        var top = 0;
        Loaded += (_, _) =>
        {
            handle = new WindowInteropHelper(this).Handle;
            // WPF hit testing alone does not make the native window click-through.
            SetWindowLong(handle, -20, GetWindowLong(handle, -20) | 0x20 | 0x08000000);
            var screen = Forms.Screen.PrimaryScreen!;
            var bounds = screen.Bounds;
            var work = screen.WorkingArea;
            var dpi = VisualTreeHelper.GetDpi(this);
            var width = (int)Math.Ceiling(Width * dpi.DpiScaleX);
            var height = (int)Math.Ceiling(Height * dpi.DpiScaleY);
            startX = bounds.Left;
            endX = bounds.Right - width;
            // Walk inside the bottom taskbar; use the bottom edge when it is hidden.
            top = work.Bottom < bounds.Bottom ? work.Bottom + (bounds.Bottom - work.Bottom - height) / 2 : bounds.Bottom - height;
            if (work.Top > bounds.Top) top = bounds.Top + (work.Top - bounds.Top - height) / 2;
            top = Math.Clamp(top, bounds.Top, bounds.Bottom - height);
            SetWindowPos(handle, new IntPtr(-1), startX, top, width, height, 0x0050);
            elapsed.Start(); timer.Start();
        };
        timer.Tick += (_, _) =>
        {
            if (elapsed.Elapsed >= duration) { Close(); return; }
            var progress = elapsed.Elapsed.TotalSeconds / duration.TotalSeconds;
            var x = (int)Math.Round(startX + (endX - startX) * progress);
            SetWindowPos(handle, new IntPtr(-1), x, top, 0, 0, 0x0011);
            if (frames.Length > 0) image.Source = frames[(int)(elapsed.Elapsed.TotalMilliseconds / 100) % frames.Length];
        };
        Closed += (_, _) => { timer.Stop(); elapsed.Stop(); };
    }
    [DllImport("user32.dll", EntryPoint = "GetWindowLongW")] private static extern int GetWindowLong(IntPtr window, int index);
    [DllImport("user32.dll", EntryPoint = "SetWindowLongW")] private static extern int SetWindowLong(IntPtr window, int index, int value);
    [DllImport("user32.dll")] private static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
}
