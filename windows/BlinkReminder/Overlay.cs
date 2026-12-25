using System;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Shapes;
using System.Windows.Threading;
using Forms = System.Windows.Forms;

namespace BlinkReminder;

internal sealed class Overlay : Window
{
    private readonly TextBlock countdown = new() { FontSize = 64, Foreground = Brushes.DeepSkyBlue, HorizontalAlignment = HorizontalAlignment.Center };
    private readonly Button skip = new() { Content = "Skip Break (Escape)", Padding = new Thickness(20, 10, 20, 10), HorizontalAlignment = HorizontalAlignment.Center };
    private readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromMilliseconds(100) };
    private bool allowedClose;
    public Overlay(Forms.Screen screen, DateTimeOffset start, Func<bool> canSkip, Action requestSkip, Action complete, string quote, Func<string> skipUnavailable)
    {
        WindowStyle = WindowStyle.None; ResizeMode = ResizeMode.NoResize; ShowInTaskbar = false;
        AllowsTransparency = true;
        Topmost = true; Background = new SolidColorBrush(Color.FromArgb(217, 0, 0, 0));
        Title = "Blink Reminder — Rest Your Eyes";
        var panel = new StackPanel { VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(40) };
        var eyes = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 0, 0, 30) };
        for (var i = 0; i < 2; i++)
        {
            var eye = new Grid { Width = 100, Height = 55, Margin = new Thickness(12) };
            eye.Children.Add(new Ellipse { Fill = Brushes.White });
            eye.Children.Add(new Ellipse { Width = 28, Height = 40, Fill = Brushes.Black });
            eyes.Children.Add(eye);
        }
        var transform = new ScaleTransform(1, 1);
        eyes.RenderTransformOrigin = new Point(.5, .5); eyes.RenderTransform = transform;
        transform.BeginAnimation(ScaleTransform.ScaleXProperty, new DoubleAnimation(1, 1.05, TimeSpan.FromSeconds(2.5)) { AutoReverse = true, RepeatBehavior = RepeatBehavior.Forever });
        var blink = new DoubleAnimationUsingKeyFrames { Duration = TimeSpan.FromSeconds(2.8), RepeatBehavior = RepeatBehavior.Forever };
        blink.KeyFrames.Add(new LinearDoubleKeyFrame(1, KeyTime.FromTimeSpan(TimeSpan.Zero)));
        blink.KeyFrames.Add(new LinearDoubleKeyFrame(1, KeyTime.FromTimeSpan(TimeSpan.FromSeconds(2.5))));
        blink.KeyFrames.Add(new LinearDoubleKeyFrame(.1, KeyTime.FromTimeSpan(TimeSpan.FromSeconds(2.65))));
        blink.KeyFrames.Add(new LinearDoubleKeyFrame(1, KeyTime.FromTimeSpan(TimeSpan.FromSeconds(2.8))));
        transform.BeginAnimation(ScaleTransform.ScaleYProperty, blink);
        panel.Children.Add(eyes);
        panel.Children.Add(new TextBlock { Text = "Rest Your Eyes", FontSize = 40, Foreground = Brushes.White, TextAlignment = TextAlignment.Center });
        panel.Children.Add(new TextBlock { Text = quote, FontSize = 23, Foreground = Brushes.LightGray, TextWrapping = TextWrapping.Wrap, TextAlignment = TextAlignment.Center, Margin = new Thickness(0, 25, 0, 25) });
        panel.Children.Add(countdown); panel.Children.Add(skip); Content = panel;
        skip.Click += (_, _) => requestSkip();
        PreviewKeyDown += (_, e) => { if (e.Key == Key.Escape) { e.Handled = true; requestSkip(); } };
        Closing += (_, e) => { if (!allowedClose) { e.Cancel = true; Dispatcher.BeginInvoke(requestSkip); } };
        Loaded += (_, _) =>
        {
            // Screen bounds are physical pixels; avoid WPF's primary-monitor DPI conversion.
            var bounds = screen.Bounds;
            SetWindowPos(new System.Windows.Interop.WindowInteropHelper(this).Handle, new IntPtr(-1), bounds.X, bounds.Y, bounds.Width, bounds.Height, 0x0040);
        };
        timer.Tick += (_, _) =>
        {
            var remaining = 20 - (DateTimeOffset.UtcNow - start).TotalSeconds;
            countdown.Text = Math.Max(0, Math.Ceiling(remaining)).ToString("0");
            skip.IsEnabled = canSkip();
            skip.Content = skip.IsEnabled ? "Skip Break (Escape)" : skipUnavailable();
            if (remaining <= 0) complete();
        };
        countdown.Text = "20"; skip.IsEnabled = canSkip();
        if (!skip.IsEnabled) skip.Content = skipUnavailable();
        timer.Start();
        Closed += (_, _) => timer.Stop();
    }
    public void Finish() { allowedClose = true; Close(); }
    [DllImport("user32.dll")] private static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
}
