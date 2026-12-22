package states.editors.charting;

/** Preview geometry is independent of sprite hitboxes, animations and scroll direction.
    Distances increase AWAY from the receptor in both scroll modes. */
class ChartHoldGeometry {
    public static inline function distance(time:Float, position:Float, pixelsPerMs:Float):Float
        return (time - position) * pixelsPerMs;

    public static inline function capStart(start:Float, end:Float, naturalHeight:Float):Float
        return end - Math.min(naturalHeight, Math.max(0, end - start));

    public static inline function visibleStart(start:Float, consumed:Bool):Float
        return consumed ? Math.max(0, start) : start;

    public static inline function top(center:Float, from:Float, to:Float, down:Bool):Float
        return center + (down ? -to : from);

    public static inline function centerOffset(trim:Float, width:Float, scale:Float):Float
        return (trim + width / 2) * scale;

    public static inline function cropIndex(from:Float, to:Float, visibleFrom:Float, steps:Int):Int {
        return to <= from ? steps : Math.floor(Math.max(0, Math.min(1, (visibleFrom - from) / (to - from))) * steps);
    }
}
