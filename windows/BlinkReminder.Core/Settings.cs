using System.Text.Json;

namespace BlinkReminder.Core;

public sealed class Settings
{
    public int IntervalSeconds { get; set; } = 1200;
    public bool StrictMode { get; set; }
    public int MaxSkipsPerHour { get; set; } = -1;
    public bool Motivation { get; set; } = true;
    public bool English { get; set; } = true;
    public bool Hindi { get; set; }
    public bool Nepali { get; set; }
    public bool UseOverlay { get; set; } = true;
    public bool CameraAutoPause { get; set; }
    public string Character { get; set; } = "off";
    public bool FirstRun { get; set; } = true;

    public void Validate()
    {
        if (!new[] { 1200, 600, 300, 60, 10 }.Contains(IntervalSeconds) ||
            !new[] { -1, 0, 1, 3, 5 }.Contains(MaxSkipsPerHour) ||
            !new[] { "off", "random", "cat", "frog", "fox" }.Contains(Character))
            throw new InvalidDataException("Invalid settings values.");
    }
}

public static class SettingsFile
{
    public static Settings Load(string path)
    {
        if (!File.Exists(path)) return new Settings();
        var settings = JsonSerializer.Deserialize<Settings>(File.ReadAllText(path))
            ?? throw new InvalidDataException("Settings must be a JSON object.");
        settings.Validate();
        return settings;
    }

    public static void Save(string path, Settings settings)
    {
        settings.Validate();
        Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(path))!);
        var temporary = path + ".tmp";
        try
        {
            using (var stream = new FileStream(temporary, FileMode.Create, FileAccess.Write, FileShare.None))
            {
                JsonSerializer.Serialize(stream, settings, new JsonSerializerOptions { WriteIndented = true });
                stream.Flush(true);
            }
            File.Move(temporary, path, true);
        }
        finally { if (File.Exists(temporary)) File.Delete(temporary); }
    }
}
