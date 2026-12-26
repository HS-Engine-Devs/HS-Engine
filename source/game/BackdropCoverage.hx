package game;

/** Geometry for an infinitely repeating, axis-aligned sprite. */
class BackdropCoverage {
    /** Round down to a pixel grid, so rounding cannot leave a subpixel gap. */
    public static function spacing(size:Float):Float {
        return Math.max(1, Math.floor(size));
    }

    /** Keep one additional tile before the viewport to cover edge sampling. */
    public static function firstTile(anchor:Float, edge:Float, step:Float):Float {
        var phase = (anchor - edge) % step;
        if (phase < 0) phase += step;
        return edge + phase - step;
    }

    /** Legacy Flixel zoom scales about the viewport center. Include the
        unzoomed viewport too, for conservative coverage on all backends. */
    public static function extent(viewSize:Float, zoom:Float):Float {
        var safeZoom = Math.isFinite(zoom) && zoom > 0 ? Math.max(0.1, zoom) : 1;
        return Math.max(viewSize, viewSize / safeZoom);
    }
}
