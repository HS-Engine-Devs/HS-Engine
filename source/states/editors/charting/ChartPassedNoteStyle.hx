package states.editors.charting;

/** Visual progression in chart-space pixels, independent of tempo or frame rate.
    Fades are reversible: only the current playhead position matters. */
class ChartPassedNoteStyle
{
    public static inline var LEVELS:Int = 12;

    public static inline function fadeSpan(noteSize:Float):Float
        return Math.max(8.0, noteSize * 0.80);

    public static function level(progress:Float):Int
    {
        var t = Math.max(0.0, Math.min(1.0, progress));
        // Ease in/out rather than an abrupt linear opacity ramp.
        var eased = t * t * (3.0 - 2.0 * t);
        return Math.round(eased * LEVELS);
    }

    public static inline function head(playheadY:Float, noteY:Float, span:Float):Int
        return level((playheadY - noteY) / Math.max(1.0, span));

    // The body gradually adopts the played tone as the hold progresses;
    // a short hold never changes more abruptly than a regular note.
    public static inline function body(playheadY:Float, noteY:Float, endY:Float, span:Float):Int
        return level((playheadY - noteY) / Math.max(Math.max(1.0, span), endY - noteY));

    public static inline function cap(playheadY:Float, endY:Float, span:Float):Int
        return head(playheadY, endY, span);
}
