namespace BlinkReminder.Core;

public sealed class Schedule(Settings settings, DateTimeOffset now)
{
    public DateTimeOffset? NextBreak { get; private set; } = now.AddSeconds(settings.IntervalSeconds);
    public DateTimeOffset? PauseUntil { get; private set; }
    public bool ManualPause { get; private set; }
    public bool CameraPause { get; private set; }
    public bool Suspended { get; private set; }
    public bool Paused => ManualPause || CameraPause || Suspended;
    public DateTimeOffset? BreakStarted { get; private set; }
    private readonly List<DateTimeOffset> skips = [];
    public void Reset(DateTimeOffset now)
    {
        NextBreak = Paused ? null : now.AddSeconds(settings.IntervalSeconds);
        if (Paused) EndBreak();
    }
    public void Pause(DateTimeOffset now, TimeSpan? duration = null)
    {
        ManualPause = true;
        PauseUntil = duration is null ? null : now + duration;
        Reset(now);
    }
    public void Resume(DateTimeOffset now) { ManualPause = false; PauseUntil = null; Reset(now); }
    public void SetCamera(bool active, DateTimeOffset now)
    {
        if (CameraPause == active) return;
        CameraPause = active;
        Reset(now);
    }
    public void SetSuspended(bool active, DateTimeOffset now) { Suspended = active; Reset(now); }
    public bool Tick(DateTimeOffset now)
    {
        if (ManualPause && PauseUntil <= now) Resume(now);
        if (Paused || NextBreak is null || now < NextBreak) return false;
        Reset(now);
        return BreakStarted is null;
    }
    public void StartBreak(DateTimeOffset now) => BreakStarted ??= now;
    public void EndBreak() => BreakStarted = null;
    public bool CanSkip(DateTimeOffset now)
    {
        skips.RemoveAll(t => now - t >= TimeSpan.FromHours(1));
        return BreakStarted is not null && !settings.StrictMode &&
            (settings.MaxSkipsPerHour == -1 || skips.Count < settings.MaxSkipsPerHour);
    }
    public bool Skip(DateTimeOffset now)
    {
        if (!CanSkip(now)) return false;
        skips.Add(now);
        EndBreak();
        return true;
    }
}
