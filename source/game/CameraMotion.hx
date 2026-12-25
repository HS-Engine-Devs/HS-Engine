package game;

/** Frame-rate independent camera math, without Flixel or per-frame allocations. */
class CameraMotion {
    /** Close an excessive gap between two drawable rectangles evenly.
        Preserve their common center and never push apart an already close pair. */
    public static function pairInset(leftRight:Float,rightLeft:Float,leftWidth:Float,rightWidth:Float, gapRatio:Float = 0.05):Float {
        var smaller = Math.max(0,Math.min(leftWidth,rightWidth));
        var ratio = Math.isFinite(gapRatio) ? Math.min(0.5,Math.max(-0.2,gapRatio)) : 0.05;
        return Math.max(0,(rightLeft-leftRight-smaller*ratio)*0.5);
    }

    /** Move a drawable rectangle so its bottom-center lands on an anchor. */
    public static function anchorDelta(x:Float,y:Float,width:Float,height:Float,
        anchorX:Float,anchorY:Float):{x:Float,y:Float} {
        return {x:anchorX-(x+width*0.5),y:anchorY-(y+height)};
    }

    /** Fit an artwork rectangle inside a viewport with HUD margins.
        Positive rightBias places the group slightly right of screen center. */
    public static function fit(left:Float,top:Float,right:Float,bottom:Float,viewportWidth:Float,viewportHeight:Float,maxZoom:Float,rightBias:Float = 0):{x:Float,y:Float,zoom:Float} {
        var width = Math.max(1,right-left);
        var height = Math.max(1,bottom-top);
        var zoom = Math.min(maxZoom,Math.min(viewportWidth*0.86/width,viewportHeight*0.76/height));
        if (!Math.isFinite(zoom) || zoom <= 0) zoom = 0.75;
        var bias = Math.isFinite(rightBias) ? Math.min(0.05,Math.max(-0.05,rightBias)) : 0;
        return {x:(left+right)*0.5-viewportWidth*bias/zoom,y:(top+bottom)*0.5-viewportHeight*0.035/zoom,zoom:zoom};
    }

    public static function weight(elapsed:Float, rate:Float):Float {
        if (!Math.isFinite(elapsed) || !Math.isFinite(rate) || elapsed <= 0 || rate <= 0) return 0;
        return 1 - Math.exp(-elapsed * rate);
    }
}
