package game;

import openfl.display.BlendMode;
import openfl.display.BitmapData;
import flixel.FlxSprite;
import flixel.animation.FlxBaseAnimation;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.FlxG;

using StringTools;

class NoteSplash extends FlxSprite
{
    public function new(x:Float, y:Float, note:Int, ?atlasPath:String, ?cachedAtlas:FlxAtlasFrames)
	{
        super(x, y);

        var noteColor:String = "purple";

        switch(note){
            case 1:
                noteColor = "blue";
            case 2:
                noteColor = "green";
            case 3:
                noteColor = "red";
        }

        // Preview has no live PlayState; existing gameplay callers keep their configured skin.
        if (atlasPath == null || atlasPath == "")
            atlasPath = PlayState.instance == null ? "noteSplashes" : PlayState.instance.noteSplashesPath;
        frames = cachedAtlas == null ? Paths.getSparrowAtlas(atlasPath) : cachedAtlas;
        antialiasing = true;
        animation.addByPrefix("splash", "note impact " + FlxG.random.int(1, 2) + " " + noteColor, 24 + FlxG.random.int(-3, 4), false);
        animation.finishCallback = function(n) { kill(); }
        replayAt(x, y);
    }

    /** Reuse an already loaded animation rather than parsing the atlas on every hit. */
    public function replayAt(x:Float, y:Float):Void {
        revive();
        active = true;
        visible = true;
        setPosition(x, y);
        animation.play("splash", true);
        alpha = 0.6;
        updateHitbox();
        offset.set(width * 0.3, height * 0.3);
        angle = FlxG.random.int(0, 359);
    }
}
