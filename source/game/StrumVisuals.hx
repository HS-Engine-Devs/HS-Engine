package game;

import flixel.FlxSprite;

using StringTools;

/** The same receptor art used by gameplay and the chart tester. Positions, scripts and tweens belong to the caller. */
class StrumVisuals {
    public static function create(x:Float, y:Float, i:Int, stage:String, ?skin:NoteSkin, modchart:Bool=false):FlxSprite {
		var babyArrow:FlxSprite = modchart ? new ModifierStrum(x,y) : new FlxSprite(x, y);
        install(babyArrow, i, stage, skin);
        babyArrow.x += Note.swagWidth * i;
        return babyArrow;
    }

    static function install(babyArrow:FlxSprite, i:Int, stage:String, skin:NoteSkin):Void {
        babyArrow.scale.set(1, 1);
        if (skin != null) {
            skin.defineStrum(babyArrow, i);
            align(babyArrow, stage, skin);
            return;
        }

		switch (stage) {
			case 'school' | 'schoolEvil':
				babyArrow.loadGraphic(Paths.image('weeb/pixelUI/arrows-pixels'), true, 17, 17);
				babyArrow.animation.add('green', [6]);
				babyArrow.animation.add('red', [7]);
				babyArrow.animation.add('blue', [5]);
				babyArrow.animation.add('purplel', [4]);

				babyArrow.setGraphicSize(Std.int(babyArrow.width * PlayState.daPixelZoom));
				babyArrow.updateHitbox();
				babyArrow.antialiasing = false;

				switch (Math.abs(i)) {
					case 0:
						babyArrow.animation.add('static', [0]);
						babyArrow.animation.add('pressed', [4, 8], 12, false);
						babyArrow.animation.add('confirm', [12, 16], 24, false);
					case 1:
						babyArrow.animation.add('static', [1]);
						babyArrow.animation.add('pressed', [5, 9], 12, false);
						babyArrow.animation.add('confirm', [13, 17], 24, false);
					case 2:
						babyArrow.animation.add('static', [2]);
						babyArrow.animation.add('pressed', [6, 10], 12, false);
						babyArrow.animation.add('confirm', [14, 18], 12, false);
					case 3:
						babyArrow.animation.add('static', [3]);
						babyArrow.animation.add('pressed', [7, 11], 12, false);
						babyArrow.animation.add('confirm', [15, 19], 24, false);
				}
			default:
				var stock = NoteSkin.stock();
                babyArrow.frames = stock != null ? stock.atlas : Paths.getSparrowAtlas('NOTE_assets');
				babyArrow.animation.addByPrefix('green', 'arrowUP');
				babyArrow.animation.addByPrefix('blue', 'arrowDOWN');
				babyArrow.animation.addByPrefix('purple', 'arrowLEFT');
				babyArrow.animation.addByPrefix('red', 'arrowRIGHT');

				babyArrow.antialiasing = true;
				babyArrow.setGraphicSize(Std.int(babyArrow.width * 0.7));

				switch (Math.abs(i)) {
					case 0:
						babyArrow.animation.addByPrefix('static', 'arrowLEFT');
						babyArrow.animation.addByPrefix('pressed', 'left press', 24, false);
						babyArrow.animation.addByPrefix('confirm', 'left confirm', 24, false);
					case 1:
						babyArrow.animation.addByPrefix('static', 'arrowDOWN');
						babyArrow.animation.addByPrefix('pressed', 'down press', 24, false);
						babyArrow.animation.addByPrefix('confirm', 'down confirm', 24, false);
					case 2:
						babyArrow.animation.addByPrefix('static', 'arrowUP');
						babyArrow.animation.addByPrefix('pressed', 'up press', 24, false);
						babyArrow.animation.addByPrefix('confirm', 'up confirm', 24, false);
					case 3:
						babyArrow.animation.addByPrefix('static', 'arrowRIGHT');
						babyArrow.animation.addByPrefix('pressed', 'right press', 24, false);
						babyArrow.animation.addByPrefix('confirm', 'right confirm', 24, false);
				}
		}

        babyArrow.animation.play("static", true);
        babyArrow.updateHitbox();
    }

    public static function applySkin(sprite:FlxSprite, lane:Int, stage:String, skin:NoteSkin):Void {
        if (sprite == null) return;
        var oldAnim = sprite.animation.curAnim == null ? "static" : sprite.animation.curAnim.name;
        var oldX = sprite.x;
        var oldY = sprite.y;
        for (name in ["static", "pressed", "confirm", "noteIdle", "purple", "purplel", "blue", "green", "red"])
            if (sprite.animation.getByName(name) != null) sprite.animation.remove(name);
        install(sprite, lane, stage, skin);
        if (sprite.animation.getByName(oldAnim) != null) sprite.animation.play(oldAnim, true);
        sprite.updateHitbox();
        sprite.setPosition(oldX, oldY);
        align(sprite, stage, skin);
    }

    /** Custom glow frames can have different trims/sizes. Keep one lane center. */
    public static function align(sprite:FlxSprite, stage:String, skin:NoteSkin):Void {
        if (sprite == null || sprite.frame == null) return;
        if (skin != null) {
            var frame = sprite.frame;
            sprite.origin.set(0, 0);
            sprite.offset.set((frame.offset.x + frame.frame.width / 2) * sprite.scale.x - Note.swagWidth / 2,
                (frame.offset.y + frame.frame.height / 2) * sprite.scale.y - Note.swagWidth / 2);
        } else {
            sprite.centerOrigin();
            sprite.centerOffsets();
            if (stage != null && !stage.startsWith("school") && sprite.animation.curAnim != null
                && sprite.animation.curAnim.name == "confirm") {
                sprite.offset.x -= 13;
                sprite.offset.y -= 13;
            }
        }
    }
}
