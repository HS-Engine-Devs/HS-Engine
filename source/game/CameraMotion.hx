package game;

/** Frame-rate independent camera math, without Flixel or per-frame allocations. */
class CameraMotion {
    public static function weight(elapsed:Float, rate:Float):Float {
        if (!Math.isFinite(elapsed) || !Math.isFinite(rate) || elapsed <= 0 || rate <= 0) return 0;
        return 1 - Math.exp(-elapsed * rate);
    }
}
