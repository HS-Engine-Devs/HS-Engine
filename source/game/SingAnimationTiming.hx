package game;

/** Animation timing only: it never changes the chart, hit windows, or score. */
class SingAnimationTiming {
    public static inline function isSinging(name:String):Bool {
        return name != null && StringTools.startsWith(name,"sing");
    }

    public static inline function advance(holdSeconds:Float, elapsed:Float, name:String):Float {
        return isSinging(name) ? holdSeconds + elapsed : 0;
    }

    /** Sustain ticks keep their current pose/loop; new taps or directions restart. */
    public static inline function shouldRestart(current:String, requested:String, sustain:Bool):Bool {
        return !sustain || (current != requested && current != requested + "-loop");
    }

    public static function canReturnToIdle(name:String, holdSeconds:Float, stepMs:Float,
            singDuration:Float, holding:Bool, allowMiss:Bool = false):Bool {
        if (holding || !isSinging(name) || (!allowMiss && StringTools.endsWith(name,"miss"))) return false;
        return holdSeconds >= stepMs * 0.001 * singDuration;
    }

    /** Only a successful hold head or sustain segment extends the autoplay hold. */
    public static function extendHold(currentEnd:Float, strumTime:Float, length:Float, sustain:Bool):Float {
        if (!Math.isFinite(strumTime)) return currentEnd;
        if (Math.isFinite(length) && length > 0) return Math.max(currentEnd,strumTime + length);
        return sustain ? Math.max(currentEnd,strumTime) : currentEnd;
    }
}
