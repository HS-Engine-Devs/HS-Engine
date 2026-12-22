package system;

/** Pure number adjustment; avoid binary drift when editing decimal steps. */
class OptionNumberMath {
    static function decimals(value:Float):Int {
        if (!Math.isFinite(value) || value == 0) return 0;
        var scaled = Math.abs(value);
        for (i in 0...13) {
            if (Math.abs(scaled - Math.fround(scaled)) <= 0.00000001 * Math.min(1, scaled))
                return i;
            scaled *= 10;
        }
        return 12;
    }

    public static function rounded(value:Float, step:Float, min:Float, max:Float):Float {
        var precision = Math.max(decimals(step), Math.max(decimals(min), decimals(max)));
        var scale = Math.pow(10, precision);
        return Math.fround(value * scale) / scale;
    }

    public static function advance(value:Float, min:Float, max:Float, step:Float,
        direction:Int, count:Int = 1, wrap:Bool = true):Float {
        if (!Math.isFinite(value) || !Math.isFinite(min) || !Math.isFinite(max)
            || !Math.isFinite(step) || max < min || step <= 0 || count <= 0 || direction == 0)
            return value;
        if (wrap) {
            if (direction > 0 && value >= max) return min;
            if (direction < 0 && value <= min) return max;
        }
        var result = rounded(value + step * direction * count, step, min, max);
        return Math.max(min, Math.min(max, result));
    }
}
