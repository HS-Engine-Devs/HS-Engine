package game;

/** Pure, bounded visual math. Remaining time is in milliseconds. */
class ModchartMath {
    public static inline function unit(value:Float):Float return Math.max(0, Math.min(1, value));

    public static inline function curve(remaining:Float, approach:Float, amplitude:Float):Float {
        var t = unit(remaining / Math.max(1, approach));
        return amplitude * t * t;
    }

    public static inline function spin(remaining:Float, approach:Float, turns:Float):Float {
        return 360 * turns * unit(remaining / Math.max(1, approach));
    }

    public static inline function fade(remaining:Float, start:Float, end:Float, hidden:Bool):Float {
        var t = unit((remaining - end) / Math.max(0.001, start - end));
        var eased = t * t * (3 - 2 * t);
        return hidden ? eased : 1 - eased;
    }
}
