package game;

import flixel.FlxCamera;
import flixel.FlxSprite;

/** Small shared-texture tiler for backgrounds on legacy flixel-addons.
    Draw a single sprite multiple times; no new textures or objects per frame. */
class TiledSkyBackdrop extends FlxSprite {
    var tileCamera:FlxCamera;
    var phaseSource:TiledSkyBackdrop;
    var drawingTiles:Bool = false;

    public function new(graphic:Dynamic, camera:FlxCamera, ?source:TiledSkyBackdrop) {
        super();
        tileCamera = camera;
        phaseSource = source;
        loadGraphic(graphic);
        cameras = [camera];
    }

    // Legacy sprite culling can reject zoomed-out tiles outside the nominal
    // camera rectangle. Our loop already limits drawing to the expanded view.
    override public function isOnScreen(?Camera:FlxCamera):Bool {
        return drawingTiles || super.isOnScreen(Camera);
    }

    override public function draw():Void {
        if (alpha <= 0 || tileCamera == null || frameWidth <= 0 || frameHeight <= 0) return;
        var tileWidth = frameWidth * Math.abs(scale.x);
        var tileHeight = frameHeight * Math.abs(scale.y);
        if (!Math.isFinite(tileWidth) || !Math.isFinite(tileHeight) || tileWidth < 1 || tileHeight < 1) return;
        var stepX = BackdropCoverage.spacing(tileWidth);
        var stepY = BackdropCoverage.spacing(tileHeight);
        var viewWidth = BackdropCoverage.extent(tileCamera.width, tileCamera.zoom);
        var viewHeight = BackdropCoverage.extent(tileCamera.height, tileCamera.zoom);
        var left = tileCamera.scroll.x * scrollFactor.x - (viewWidth - tileCamera.width) * 0.5;
        var top = tileCamera.scroll.y * scrollFactor.y - (viewHeight - tileCamera.height) * 0.5;
        if (!Math.isFinite(left) || !Math.isFinite(top)) return;

        var oldX = x;
        var oldY = y;
        // The overlay shares the base's exact phase even after a pause or seek.
        var anchorX = phaseSource == null ? oldX : phaseSource.x;
        var anchorY = phaseSource == null ? oldY : phaseSource.y;
        if (!Math.isFinite(anchorX) || !Math.isFinite(anchorY)) return;
        var startX = BackdropCoverage.firstTile(anchorX, left, stepX);
        var startY = BackdropCoverage.firstTile(anchorY, top, stepY);
        var columns = Std.int(Math.ceil(viewWidth / stepX)) + 3;
        var rows = Std.int(Math.ceil(viewHeight / stepY)) + 3;

        drawingTiles = true;
        for (row in 0...rows) {
            y = startY + row * stepY;
            for (column in 0...columns) {
                x = startX + column * stepX;
                super.draw();
            }
        }
        x = oldX;
        y = oldY;
        drawingTiles = false;
    }

    override public function destroy():Void {
        phaseSource = null;
        tileCamera = null;
        super.destroy();
    }
}
