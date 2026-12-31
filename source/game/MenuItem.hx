package game;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.group.FlxSpriteGroup;
import flixel.util.FlxColor;

using StringTools;

class MenuItem extends FlxSpriteGroup
{
	// Relative index (kept for menu/script compatibility). StoryMenuState
	// positions every item using its measured banner height.
	public var targetY:Float = 0;
	public var week:FlxSprite;
	public var flashingInt:Int = 0;

	public function new(x:Float, y:Float, texture:String)
	{
		super(x, y);
		week = new FlxSprite().loadGraphic(Paths.image('storymenu/' + texture));
		antialiasing = true;
		add(week);
	}

	/** Keep exceptionally large mod banners inside the visible menu.
	    Normal-sized graphics stay at their native scale. */
	public function fitBanner(maxWidth:Float, maxHeight:Float):Void
	{
		var w:Float = Math.max(1, week.frameWidth);
		var h:Float = Math.max(1, week.frameHeight);
		var factor:Float = Math.min(1, Math.min(Math.max(1, maxWidth) / w, Math.max(1, maxHeight) / h));
		week.scale.set(factor, factor);
		week.updateHitbox();
	}

	public function changeGraphic(weekName:String)
	{
		#if sys
		week.visible = true;

		var fileName:String = weekName.trim();

		if (fileName != null && fileName.length > 0)
		{
			week.loadGraphic(Paths.image('storymenu/' + fileName));
		}
		#end
	}

	private var isFlashing:Bool = false;

	public function startFlashing():Void
	{
		isFlashing = true;
	}

	// if it runs at 60fps, fake framerate will be 6
	// if it runs at 144 fps, fake framerate will be like 14, and will update the graphic every 0.016666 * 3 seconds still???
	// so it runs basically every so many seconds, not dependant on framerate??
	// I'm still learning how math works thanks whoever is reading this lol
	var fakeFramerate:Int = Math.round((1 / FlxG.elapsed) / 10);

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (isFlashing)
			flashingInt += 1;

		if (flashingInt % fakeFramerate >= Math.floor(fakeFramerate / 2))
			week.color = 0xFF33ffff;
		else
			week.color = FlxColor.WHITE;
	}
}
