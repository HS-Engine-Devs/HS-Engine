package game;

import flixel.FlxCamera;
import flixel.FlxObject;
import game.CameraCinematics.CinematicFrame;

/** Composes a temporary presentation layer over normal gameplay camera values.
    Remove before scripts/tweens run so values never accumulate frame to frame.
    If an external tween already replaced a property, leave its new value alone. */
class CameraCinematicOverlay {
    var follow:FlxObject;
    var game:FlxCamera;
    var hud:FlxCamera;
    var x = new OverlayValue();
    var y = new OverlayValue();
    var gameZoom = new OverlayValue();
    var hudZoom = new OverlayValue();
    var gameRoll = new OverlayValue();
    var hudRoll = new OverlayValue();

    public function new() {}

    public function apply(frame:CinematicFrame, target:FlxObject, game:FlxCamera, hud:FlxCamera):Void {
        remove();
        this.game = game;
        this.hud = hud;
        // A custom script may have changed the camera's follow target.
        // Never steal the camera from that script.
        follow = game != null && game.target == target ? target : null;
        if (follow != null) {
            if (frame.x != 0) follow.x = x.set(follow.x,follow.x+frame.x);
            if (frame.y != 0) follow.y = y.set(follow.y,follow.y+frame.y);
        }
        if (game != null) {
            if (frame.gameZoom != 1) {
                game.zoom = gameZoom.set(game.zoom,Math.max(0.05,game.zoom*frame.gameZoom));
                gameZoom.applied = game.zoom;
            }
            if (frame.gameRoll != 0) {
                game.angle = gameRoll.set(game.angle,game.angle+frame.gameRoll);
                gameRoll.applied = game.angle;
            }
        }
        if (hud != null) {
            if (frame.hudZoom != 1) {
                hud.zoom = hudZoom.set(hud.zoom,Math.max(0.05,hud.zoom*frame.hudZoom));
                hudZoom.applied = hud.zoom;
            }
            if (frame.hudRoll != 0) {
                hud.angle = hudRoll.set(hud.angle,hud.angle+frame.hudRoll);
                hudRoll.applied = hud.angle;
            }
        }
    }

    public function remove():Void {
        if (follow != null) {
            if (x.active) follow.x = x.restore(follow.x);
            if (y.active) follow.y = y.restore(follow.y);
        }
        if (game != null) {
            if (gameZoom.active) game.zoom = gameZoom.restore(game.zoom);
            if (gameRoll.active) game.angle = gameRoll.restore(game.angle);
        }
        if (hud != null) {
            if (hudZoom.active) hud.zoom = hudZoom.restore(hud.zoom);
            if (hudRoll.active) hud.angle = hudRoll.restore(hud.angle);
        }
        follow = null; game = null; hud = null;
    }
}

private class OverlayValue {
    public var active:Bool = false;
    public var applied:Float = 0;
    var original:Float = 0;

    public function new() {}

    public inline function set(base:Float,value:Float):Float {
        original = base; applied = value; active = true;
        return value;
    }

    public inline function restore(current:Float):Float {
        active = false;
        return Math.abs(current-applied) < 0.00001 ? original : current;
    }
}
