package substates;

import flixel.FlxG;
import flixel.FlxObject;
import flixel.FlxSprite;
import flixel.FlxSubState;
import flixel.math.FlxPoint;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import haxe.display.Display.Package;

class GameOverSubstate extends MusicBeatSubstate
{
	var bf:Boyfriend;
	var camFollow:FlxObject;

	var stageSuffix:String = "";
	var randomGameover:Int = 1;
	var daBf:String = '';

	var retryButton:FlxSprite;
	var nene:FlxSprite;

	public function new(x:Float, y:Float)
	{
		var daStage = PlayState.curStage;
		switch (daStage)
		{
			case 'school' | 'schoolEvil':
				stageSuffix = '-pixel';
				daBf = 'bf-pixel-dead';
			case 'phillyStreets':
				daBf = "pico-playable";
			case 'phillyBlazin':
				daBf = "pico-blazin";
			default:
				daBf = 'bf';
		}

		var daSong = PlayState.SONG.song.toLowerCase();

		switch (daSong)
		{
			case 'stress':
				daBf = 'bf-holding-gf-dead';
		}

		#if sys
        PlayState.instance.setOnScripts("daBf", daBf);
		#end

		super();

		Logger.info("Game over: " + daSong + " | stage=" + daStage + " | position=" + Std.int(Conductor.songPosition) + " ms");
		Conductor.songPosition = 0;

		bf = new Boyfriend(x, y, daBf);

		if (PlayState.curStage == "phillyStreets") {
		    nene = new FlxSprite(PlayState.instance.gf.getScreenPosition().x + 135, PlayState.instance.gf.getScreenPosition().y - 20);
		    nene.frames = Paths.getSparrowAtlas("NeneKnifeToss");
		    nene.antialiasing = true;
		    nene.animation.addByPrefix("throw", "knife toss", 24, false);
		    nene.animation.play("throw");
		    nene.animation.finishCallback = function(name:String) {
		    	nene.visible = false;
		    }
		    add(nene);

			add(bf);

			retryButton = new FlxSprite(bf.x - 70, bf.y - 270);
			retryButton.frames = Paths.getSparrowAtlas("Pico_Death_Retry");
			retryButton.animation.addByPrefix("loop", "Retry Text Loop", 24);
			retryButton.animation.addByPrefix("confirm", "Retry Text Confirm", 24, false);
			retryButton.animation.play("loop");
			retryButton.centerOffsets();
			retryButton.antialiasing = true;
			retryButton.visible = false;
			add(retryButton);
	    } else {
			add(bf);
		}

		camFollow = new FlxObject(bf.getGraphicMidpoint().x, bf.getGraphicMidpoint().y, 1, 1);
		add(camFollow);

		if (PlayState.curStage == "phillyStreets" || PlayState.curStage == "phillyBlazin") {
			FlxG.sound.play(Paths.sound('fnf_loss_sfx-pico-gutpunch', 'weekend1'));
		} else {
		    FlxG.sound.play(Paths.sound('fnf_loss_sfx' + stageSuffix));
		}
		Conductor.changeBPM(100);

		// FlxG.camera.followLerp = 1;
		// FlxG.camera.focusOn(FlxPoint.get(FlxG.width / 2, FlxG.height / 2));
		FlxG.camera.scroll.set();
		FlxG.camera.target = null;

		bf.playAnim('firstDeath');

		var randomCensor:Array<Int> = [];
		randomCensor = [1, 3, 8, 13, 17, 21];
		randomGameover = FlxG.random.int(1, 25, randomCensor);
	}

	var playingDeathSound:Bool = false;

	override function update(elapsed:Float)
	{
		// makes the lerp non-dependant on the framerate
		// FlxG.camera.followLerp = CoolUtil.camLerpShit(0.01);

		super.update(elapsed);

		if (controls.ACCEPT)
		{
			endBullshit();
		}

		if (controls.BACK)
		{
			PlayState.deathCounter = 0;
			PlayState.seenCutscene = false;
			FlxG.sound.music.stop();

            if (PlayState.instance != null && PlayState.instance.chartTestMode)
                PlayState.instance.returnToChartEditor();
			else if (PlayState.isStoryMode)
				FlxG.switchState(new StoryMenuState());
			else
				FlxG.switchState(new FreeplayState());
		}

		if (bf.animation.curAnim.name == 'firstDeath' && bf.animation.curAnim.curFrame == 12)
		{
			FlxG.camera.follow(camFollow, LOCKON, 0.01);
		}

		switch (PlayState.storyWeek)
		{
			case 7:
				if (bf.animation.curAnim.name == 'firstDeath' && bf.animation.curAnim.finished && !playingDeathSound)
				{
					playingDeathSound = true;

					bf.startedDeath = true;
					coolStartDeath(0.2);

					FlxG.sound.play(Paths.sound('jeffGameover/jeffGameover-' + randomGameover), 1, false, null, true, function()
					{
						if (!isEnding)
							FlxG.sound.music.fadeIn(4, 0.2, 1);
					});
				}
			default:
				if (bf.animation.curAnim.name == 'firstDeath' && bf.animation.curAnim.curFrame == 35)
				{
					if (PlayState.curStage == "phillyStreets")
						retryButton.visible = true;
				}

				if (bf.animation.curAnim.name == 'firstDeath' && bf.animation.curAnim.finished)
				{
					bf.startedDeath = true;
					coolStartDeath();
				}
		}

		if (FlxG.sound.music.playing)
		{
			Conductor.songPosition = FlxG.sound.music.time;
		}
	}

	private function coolStartDeath(?vol:Float = 1):Void
	{
		if (!isEnding) {
			if (PlayState.curStage == "phillyStreets" || PlayState.curStage == "phillyBlazin") {
			    FlxG.sound.playMusic(Paths.music('gameOver-pico', "weekend1"), vol);
			} else {
				FlxG.sound.playMusic(Paths.music('gameOver' + stageSuffix), vol);
			}
		}
	}

	override function beatHit()
	{
		super.beatHit();

		FlxG.log.add('beat');
	}

	var isEnding:Bool = false;

	function endBullshit():Void
	{
		if (!isEnding)
		{
			isEnding = true;
			bf.playAnim('deathConfirm', true);

			if (PlayState.curStage == "phillyStreets"){
				retryButton.visible = true;
				retryButton.animation.play("confirm", true);
				retryButton.centerOffsets();
				retryButton.x += 15;
			}

			FlxG.sound.music.stop();
			if (PlayState.curStage == "phillyStreets" || PlayState.curStage == "phillyBlazin") {
			    FlxG.sound.play(Paths.music('gameOverEnd-pico', 'weekend1'));
			} else {
				FlxG.sound.play(Paths.music('gameOverEnd' + stageSuffix));
			}

			new FlxTimer().start(0.7, function(tmr:FlxTimer)
			{
				FlxG.camera.fade(FlxColor.BLACK, 2, false, function()
				{
					var game = PlayState.instance;
                    var next = game != null && game.chartTestMode ? game.newChartTest() : new PlayState();
                    LoadingState.loadAndSwitchState(next, false, true);
				});
			});
		}
	}
}
