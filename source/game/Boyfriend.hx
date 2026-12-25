package game;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.util.FlxTimer;

using StringTools;

class Boyfriend extends Character
{
	public function new(x:Float, y:Float, ?char:String = 'bf')
	{
		super(x, y, char, true);
	}

	public var startedDeath:Bool = false;

	override function update(elapsed:Float)
	{
		if (!debugMode && animation.curAnim != null)
		{
            // Character.update owns holdTimer for every player skin.
			if (animation.curAnim.name.endsWith('miss') && animation.curAnim.finished && !debugMode && canAutoAnim)
			{
				playAnim('idle', true, false, 10);
			}

			// Death screens need a continuous pose even if a character's
			// deathLoop metadata was exported with loop=false.
			if (startedDeath && animation.curAnim.finished && animation.getByName('deathLoop') != null
				&& (animation.curAnim.name == 'firstDeath' || animation.curAnim.name == 'deathLoop'))
			{
				playAnim('deathLoop', true);
			}
		}

		super.update(elapsed);
	}
}
