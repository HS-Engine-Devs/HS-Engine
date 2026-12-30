package system;

/** The native swap interval controls presentation; this is only the engine's
    scheduling target. Leave headroom so the software limiter does not fight VSync. */
class FramePacing {
    public static function target(manualCap:Int, vsyncActive:Bool, refreshRate:Int):Int {
        if (!vsyncActive) return Std.int(Math.max(1, manualCap));
        if (refreshRate <= 0) return 360;
        return Std.int(Math.max(60, Math.ceil(refreshRate * 1.2)));
    }
}
