using BlinkReminder.Core;
static void Check(bool condition, string name) { if (!condition) throw new Exception(name); Console.WriteLine("PASS " + name); }
var now = DateTimeOffset.Parse("2026-01-01T00:00:00Z");
var settings = new Settings { IntervalSeconds = 10, MaxSkipsPerHour = 1 };
var clock = new Schedule(settings, now);
Check(!clock.Tick(now.AddSeconds(9)) && clock.Tick(now.AddSeconds(10)), "interval deadline");
clock.StartBreak(now);
Check(clock.Skip(now), "skip is available immediately, matching macOS");
clock.StartBreak(now.AddSeconds(30));
Check(!clock.Skip(now.AddSeconds(34)), "hourly quota shared between breaks");
Check(clock.Skip(now.AddHours(1)), "rolling quota expires at exactly one hour");
clock.StartBreak(now);
settings.StrictMode = true;
Check(!clock.Skip(now.AddSeconds(5)), "strict mode prevents skipping");
clock.EndBreak();
clock.Pause(now, TimeSpan.FromMinutes(15));
Check(clock.NextBreak is null && !clock.Tick(now.AddMinutes(14)), "timed pause suppresses reminder");
clock.Tick(now.AddMinutes(15));
Check(!clock.Paused && clock.NextBreak == now.AddMinutes(15).AddSeconds(10), "timed resume resets deadline");
clock.SetCamera(true, now); clock.Pause(now); clock.SetCamera(false, now);
Check(clock.Paused && clock.NextBreak is null, "camera end preserves manual pause");
clock.Resume(now); clock.SetSuspended(true, now); clock.SetSuspended(false, now.AddHours(2));
Check(clock.NextBreak == now.AddHours(2).AddSeconds(10), "wake resets deadline");
settings.MaxSkipsPerHour = -1;
clock.StartBreak(now); clock.Pause(now);
Check(clock.BreakStarted is null && !clock.CanSkip(now), "manual pause cancels an active break");
clock.Resume(now); clock.StartBreak(now); clock.SetCamera(true, now);
Check(clock.BreakStarted is null && clock.NextBreak is null, "camera pause cancels an active break");
clock.Pause(now, TimeSpan.FromMinutes(15)); clock.Tick(now.AddMinutes(15));
Check(!clock.ManualPause && clock.CameraPause && clock.NextBreak is null, "timed pause expiry cannot override camera pause");
clock.SetCamera(false, now.AddMinutes(16));
Check(clock.NextBreak == now.AddMinutes(16).AddSeconds(10), "camera stop starts a fresh interval");
clock.StartBreak(now); clock.SetSuspended(true, now);
Check(clock.BreakStarted is null, "suspend cancels an active break");
var defaults = new Settings();
Check(defaults.UseOverlay && !defaults.CameraAutoPause, "overlay default and experimental camera opt-in");
Check(defaults.Character == "off", "tray characters are off by default");
var path = Path.Combine(Path.GetTempPath(), "blink-tests-" + Guid.NewGuid(), "settings.json");
try
{
    SettingsFile.Save(path, settings);
    Check(SettingsFile.Load(path).StrictMode, "settings round trip");
    settings.UseOverlay = false; SettingsFile.Save(path, settings);
    Check(!SettingsFile.Load(path).UseOverlay, "notification mode persists");
    settings.Character = "off"; SettingsFile.Save(path, settings);
    Check(SettingsFile.Load(path).Character == "off", "characters can be disabled persistently");
    settings.Character = "fox"; SettingsFile.Save(path, settings);
    Check(SettingsFile.Load(path).Character == "fox" && !File.Exists(path + ".tmp"), "atomic replacement");
    File.WriteAllText(path, "{broken");
    try { SettingsFile.Load(path); throw new Exception("Expected parse error"); } catch (System.Text.Json.JsonException) { }
    Check(File.ReadAllText(path) == "{broken", "corrupt settings retained");
    settings.IntervalSeconds = 0;
    try { SettingsFile.Save(path, settings); throw new Exception("Expected validation error"); } catch (InvalidDataException) { }
    Check(File.ReadAllText(path) == "{broken", "invalid settings do not overwrite file");
}
finally { Directory.Delete(Path.GetDirectoryName(path)!, true); }
