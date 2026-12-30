package states.editors.charting;

/** Audio-lookahead clock for editor ticks. Its scheduling frontier is separate
    from the reported audio position so that early cues never fire twice. */
class ChartHitsoundClock
{
    // Small compensation for the update/audio output delay. Set to 0 for
    // uncompensated, exact crossing detection.
    public static inline var LEAD_MS:Float = 25.0;
    public static inline var MAX_JUMP_MS:Float = 250.0;
    public var from(default, null):Float = 0;
    public var to(default, null):Float = 0;
    public var active(default, null):Bool = false;
    var previous:Float = 0;
    var scheduledThrough:Float = 0;

    public function new() {}

    public function reset(time:Float, playing:Bool, includeStart:Bool = false):Void {
        previous = time;
        scheduledThrough = includeStart ? time - 0.001 : time;
        from = to = scheduledThrough;
        active = playing;
    }

    /** Return the next non-overlapping interval (from, to]. No backlog is
        replayed on an explicit/large clock jump, and small clock jitter
        never moves the frontier backwards. */
    public function advance(time:Float, playing:Bool, limit:Float):Bool {
        if (!Math.isFinite(time) || !Math.isFinite(limit)) return false;
        if (!playing) {
            reset(time, false);
            return false;
        }
        if (!active) reset(time, true, true);
        if (time < previous - 2 || time - previous > MAX_JUMP_MS) {
            reset(time, true);
            return false;
        }
        previous = Math.max(previous, time);
        var horizon = Math.min(time + LEAD_MS, limit);
        if (horizon <= scheduledThrough) return false;
        from = scheduledThrough;
        to = horizon;
        scheduledThrough = horizon;
        return true;
    }
}
