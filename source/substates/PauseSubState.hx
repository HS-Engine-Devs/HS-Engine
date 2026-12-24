package substates;

import system.Controls.Control;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxSubState;
import flixel.addons.transition.FlxTransitionableState;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.input.keyboard.FlxKey;
import flixel.system.FlxSound;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import system.OptionKeyRepeat;

class PauseSubState extends MusicBeatSubstate
{
	var grpMenuShit:FlxTypedGroup<Alphabet>;

	var menuItems:Array<String> = ['Resume', 'Restart Song', 'Exit to menu'];
	var curSelected:Int = 0;

	var pauseMusic:FlxSound;

    var seekPanel:FlxTypedGroup<FlxSprite>;
    var seekTimeText:FlxText;
    var seekRangeText:FlxText;
    var seekProgress:FlxSprite;
    var seekEditing:Bool = false;
    var seekSeconds:Int = 0;
    var seekMax:Int = 0;
    var seekSecondRepeat:OptionKeyRepeat = new OptionKeyRepeat();
    var seekMinuteRepeat:OptionKeyRepeat = new OptionKeyRepeat();

    public static var goToStory:Bool = true;
	public static var goToFreeplay:Bool = true;

	public function new(x:Float, y:Float)
	{
		super();
        if (PlayState.instance != null && PlayState.instance.chartTestMode)
            menuItems = ['Resume', 'Seek to Time', 'Restart Song', 'Disable Chart Mode', 'Exit to Chart Editor'];

		pauseMusic = new FlxSound().loadEmbedded(Paths.music('breakfast'), true, true);
		pauseMusic.volume = 0;
		pauseMusic.play(false, FlxG.random.int(0, Std.int(pauseMusic.length / 2)));

		FlxG.sound.list.add(pauseMusic);

		var bg:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		bg.alpha = 0;
		bg.scrollFactor.set();
		add(bg);

		var levelInfo:FlxText = new FlxText(20, 15, 0, "", 32);
		levelInfo.text += PlayState.SONG.song;
		levelInfo.scrollFactor.set();
		levelInfo.setFormat(Paths.font("vcr.ttf"), 32);
		levelInfo.updateHitbox();
		add(levelInfo);

		var levelDifficulty:FlxText = new FlxText(20, 15 + 32, 0, "", 32);
		levelDifficulty.text += PlayState.storyDifficultyText.toUpperCase();
		levelDifficulty.scrollFactor.set();
		levelDifficulty.setFormat(Paths.font('vcr.ttf'), 32);
		levelDifficulty.updateHitbox();
		add(levelDifficulty);

		var deathCounter:FlxText = new FlxText(20, 15 + 64, 0, "", 32);
		deathCounter.text = "Blue balled: " + PlayState.deathCounter;
		deathCounter.scrollFactor.set();
		deathCounter.setFormat(Paths.font('vcr.ttf'), 32);
		deathCounter.updateHitbox();
		add(deathCounter);

		levelDifficulty.alpha = 0;
		levelInfo.alpha = 0;
		deathCounter.alpha = 0;

		levelInfo.x = FlxG.width - (levelInfo.width + 20);
		levelDifficulty.x = FlxG.width - (levelDifficulty.width + 20);
		deathCounter.x = FlxG.width - (deathCounter.width + 20);

		FlxTween.tween(bg, {alpha: 0.6}, 0.4, {ease: FlxEase.quartInOut});
		FlxTween.tween(levelInfo, {alpha: 1, y: 20}, 0.4, {ease: FlxEase.quartInOut, startDelay: 0.3});
		FlxTween.tween(levelDifficulty, {alpha: 1, y: levelDifficulty.y + 5}, 0.4, {ease: FlxEase.quartInOut, startDelay: 0.5});
		FlxTween.tween(deathCounter, {alpha: 1, y: deathCounter.y + 5}, 0.4, {ease: FlxEase.quartInOut, startDelay: 0.7});

		grpMenuShit = new FlxTypedGroup<Alphabet>();
		add(grpMenuShit);

		for (i in 0...menuItems.length)
		{
			var songText:Alphabet = new Alphabet(0, (70 * i) + 30, menuItems[i], true, false);
			songText.isMenuItem = true;
			songText.targetY = i;
			grpMenuShit.add(songText);
		}

		changeSelection();
        if (PlayState.instance != null && PlayState.instance.chartTestMode) createSeekPanel();

		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];
	}

	override function update(elapsed:Float)
	{
		if (pauseMusic.volume < 0.5)
			pauseMusic.volume += 0.01 * elapsed;

		super.update(elapsed);
		if (system.StateTransition.isBusy()) return;
        if (seekEditing) {
            updateSeekPanel(elapsed);
            return;
        }

		var upP = controls.UP_P;
		var downP = controls.DOWN_P;
		var accepted = controls.ACCEPT;

		if (upP)
		{
			changeSelection(-1);
		}
		if (downP)
		{
			changeSelection(1);
		}

		if (accepted)
		{
			var daSelected:String = menuItems[curSelected];
			Logger.info("Pause menu action: " + daSelected);

			switch (daSelected)
			{
				case "Resume":
					PlayState.instance.resume();
					close();
                case "Seek to Time":
                    openSeekPanel();
				case "Restart Song":
                    if (PlayState.instance != null && PlayState.instance.chartTestMode) {
                        var game = PlayState.instance;
                        game.stopChartTestAudio();
                        system.StateTransition.switchTo(game.newChartTest());
                    } else
					    system.StateTransition.run(function() FlxG.resetState(), null, true, true);
                case "Disable Chart Mode":
                    var game = PlayState.instance;
                    if (game != null && game.disableChartMode()) {
                        pauseMusic.stop();
                        game.resume();
                        close();
                        return;
                    }
                case "Exit to Chart Editor":
                    if (PlayState.instance != null) PlayState.instance.returnToChartEditor();
				case "Exit to menu":
					PlayState.deathCounter = 0;
					if (PlayState.isStoryMode) {
						if (goToStory)
						    FlxG.switchState(new StoryMenuState());
					} else {
						if (goToFreeplay)
						    FlxG.switchState(new FreeplayState());
					}
					scriptSubstate.callFunction("exitToMenu", []);
			}
		}

		if (FlxG.keys.justPressed.J)
		{
			// for reference later!
			// PlayerSettings.player1.controls.replaceBinding(Control.LEFT, Keys, FlxKey.J, null);
		}
	}

    function panelText(x:Float, y:Float, width:Float, label:String, size:Int, color:FlxColor):FlxText {
        var text = new FlxText(x, y, width, label, size);
        text.setFormat(Paths.font("vcr.ttf"), size, color, CENTER);
        text.scrollFactor.set();
        seekPanel.add(text);
        return text;
    }

    function panelRect(x:Float, y:Float, width:Int, height:Int, color:FlxColor):FlxSprite {
        var sprite = new FlxSprite(x, y).makeGraphic(width, height, color);
        sprite.scrollFactor.set();
        seekPanel.add(sprite);
        return sprite;
    }

    function createSeekPanel():Void {
        seekPanel = new FlxTypedGroup<FlxSprite>();
        add(seekPanel);
        var w:Int = Std.int(Math.min(560, FlxG.width - 32));
        var h:Int = 254;
        var x:Float = (FlxG.width - w) / 2;
        var y:Float = (FlxG.height - h) / 2;
        var shade = panelRect(0, 0, FlxG.width, FlxG.height, FlxColor.BLACK);
        shade.alpha = 0.62;
        panelRect(x - 2, y - 2, w + 4, h + 4, 0xFF30445B);
        panelRect(x, y, w, h, 0xFF131D2B);
        panelRect(x, y, w, 3, 0xFF59DEC9);
        panelText(x, y + 15, w, "SEEK TO TIME", 24, 0xFFE7F1F8);
        seekTimeText = panelText(x, y + 54, w, "00:00", 54, 0xFF59DEC9);
        seekRangeText = panelText(x, y + 124, w, "", 16, 0xFF98ACC2);
        panelRect(x + 32, y + 154, w - 64, 8, 0xFF30445B);
        seekProgress = panelRect(x + 32, y + 154, w - 64, 8, 0xFF59DEC9);
        seekProgress.origin.set(0, 0);
        panelText(x, y + 181, w, "LEFT / RIGHT: 1 sec   UP / DOWN: 1 min", 16, 0xFFE7F1F8);
        panelText(x, y + 213, w, "ACCEPT: seek     BACK: cancel", 17, 0xFF98ACC2);
        seekPanel.visible = false;
        seekPanel.active = false;
    }

    static function formatSeekTime(seconds:Int):String {
        var minutes = Std.int(seconds / 60);
        var remainder = seconds % 60;
        return StringTools.lpad(Std.string(minutes), "0", 2) + ":" + StringTools.lpad(Std.string(remainder), "0", 2);
    }

    function refreshSeekPanel():Void {
        seekTimeText.text = formatSeekTime(seekSeconds);
        seekRangeText.text = "00:00  -  " + formatSeekTime(seekMax);
        seekProgress.scale.x = seekMax > 0 ? seekSeconds / seekMax : 0;
    }

    function openSeekPanel():Void {
        var game = PlayState.instance;
        if (game == null || !game.chartTestMode || seekPanel == null) return;
        seekMax = Std.int(Math.max(0, Math.ceil(game.chartTestLength / 1000) - 1));
        seekSeconds = Std.int(Math.max(0, Math.min(seekMax, Math.floor(Conductor.songPosition / 1000))));
        seekSecondRepeat.reset();
        seekMinuteRepeat.reset();
        seekEditing = true;
        seekPanel.visible = true;
        seekPanel.active = true;
        refreshSeekPanel();
    }

    function updateSeekPanel(elapsed:Float):Void {
        if (controls.BACK) {
            seekEditing = false;
            seekPanel.visible = false;
            seekPanel.active = false;
            return;
        }
        var secondDir:Int = (controls.RIGHT ? 1 : 0) - (controls.LEFT ? 1 : 0);
        var minuteDir:Int = (controls.UP ? 1 : 0) - (controls.DOWN ? 1 : 0);
        var amount = secondDir * seekSecondRepeat.tick(secondDir, controls.LEFT_P || controls.RIGHT_P, elapsed, true)
            + 60 * minuteDir * seekMinuteRepeat.tick(minuteDir, controls.UP_P || controls.DOWN_P, elapsed, false);
        if (amount != 0) {
            seekSeconds = Std.int(Math.max(0, Math.min(seekMax, seekSeconds + amount)));
            refreshSeekPanel();
        }
        if (controls.ACCEPT) {
            var game = PlayState.instance;
            if (game == null || !game.chartTestMode) return;
            // Recreate the chart from source to make backward seeks safe as well.
            Logger.log("Chart seek: requested " + seekSeconds + " seconds");
            seekEditing = false;
            pauseMusic.stop();
            game.stopChartTestAudio();
            system.StateTransition.switchTo(game.newChartTest(seekSeconds * 1000.0));
        }
    }

	override function destroy()
	{
		pauseMusic.destroy();

		super.destroy();
	}

	function changeSelection(change:Int = 0):Void
	{
		curSelected += change;

		if (curSelected < 0)
			curSelected = menuItems.length - 1;
		if (curSelected >= menuItems.length)
			curSelected = 0;

		var bullShit:Int = 0;

		for (item in grpMenuShit.members)
		{
			item.targetY = bullShit - curSelected;
			bullShit++;

			item.alpha = 0.6;
			// item.setGraphicSize(Std.int(item.width * 0.8));

			if (item.targetY == 0)
			{
				item.alpha = 1;
				// item.setGraphicSize(Std.int(item.width));
			}
		}
	}
}
