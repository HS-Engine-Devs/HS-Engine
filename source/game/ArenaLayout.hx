package game;

/** Native settings for the engine's adaptive arena. Edit here to tune the stage. */
class ArenaLayout {
    public var autoCompact:Bool = true;
    // A small overlap creates a compact composition without depending on
    // the atlas exporter’s origin. Zero or positive values keep a gap.
    public var gapRatio:Float = -0.08;
    public var alignFeet:Bool = true;
    // Absolute anchors use the visible idle artwork's bottom center.
    // Null leaves that part of the arrangement adaptive.
    public var playerAnchor:Array<Float> = null;
    public var opponentAnchor:Array<Float> = null;
    public var spectatorAnchor:Array<Float> = null;
    public var cameraAnchor:Array<Float> = null;
    public var playerOffset:Array<Float> = [0,0];
    public var opponentOffset:Array<Float> = [0,0];
    public var spectatorOffset:Array<Float> = [0,0];
    public var propOffset:Array<Float> = [0,0];
    public var cameraOffset:Array<Float> = [0,0];
    public var rightBias:Float = 0.04;
    public var cameraZoom:Float = 0; // 0 = adaptive fit
    public var holdFinalAction:Bool = true;

    public function new() {}

    /** Simultaneous final heads qualify; sustains never start another action. */
    public static function isFinalHead(time:Float,lastHeadTime:Float,isSustain:Bool):Bool {
        return !isSustain && Math.isFinite(time) && Math.isFinite(lastHeadTime)
            && lastHeadTime >= 0 && Math.abs(time-lastHeadTime) <= 0.001;
    }
}
