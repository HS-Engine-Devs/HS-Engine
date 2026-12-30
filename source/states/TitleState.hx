package states;

#if desktop
import system.Discord.DiscordClient;
import sys.thread.Thread;
#end
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.addons.display.FlxGridOverlay;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.group.FlxGroup;
import flixel.system.FlxSound;
import flixel.system.ui.FlxSoundTray;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import lime.app.Application;
import openfl.Assets;
import system.AssetCatalog;

using StringTools;

class TitleState extends MusicBeatState
{
	public static var initialized:Bool = false;
	#if desktop
	static var discordStarted:Bool = false;
	#end
	public var autoMenu(default, null):Bool = false;
	var reloadOnRoute:Bool = false;
	var introReady:Bool = false;

	public function new(autoMenu:Bool = false, reloadOnRoute:Bool = false) {
		super();
		this.autoMenu = autoMenu;
		this.reloadOnRoute = reloadOnRoute;
	}

    public static var freakyMenu:String = Paths.music("freakyMenu");
    static inline var TITLE_MUSIC_VOLUME:Float = 0.7;
    // Keep recovery local to the visible title. Hidden routes/custom menus own their audio.
    var titleMusicStarted:Bool = false;
    var musicCheckDelay:Float = -1;
    var musicRecoveryAttempted:Bool = false;

	var blackScreen:FlxSprite;
	var credGroup:FlxGroup;
	var credTextShit:Alphabet;
	var textGroup:FlxGroup;
	var ngSpr:FlxSprite;

	var curWacky:Array<String> = [];

	var wackyImage:FlxSprite;

	override public function create():Void
	{
		if (Logger.logFilePath == null) Logger.init();
		Logger.info("TitleState initialized; hidden menu route=" + autoMenu);
		// A temporary title route should not reload saved settings over live ones.
		if (!autoMenu || reloadOnRoute || PlayerSettings.player1 == null) {
			Config.load();
			Highscore.load();
			Logger.debug("Preferences and highscores loaded");
		}
		PlayerSettings.init();

		curWacky = FlxG.random.getObject(getIntroTextShit());

		super.create();

		// A return from another menu needs a fresh TitleState script, not a
		// full application restart or another visible intro.
		if (autoMenu) {
			startIntro();
		} else {
			new FlxTimer().start(1, function(tmr:FlxTimer) {
				startIntro();
			});
		}

		#if desktop
		if (!discordStarted) {
			discordStarted = true;
			DiscordClient.initialize();
			Application.current.onExit.add(function(exitCode) {
				DiscordClient.shutdown();
			});
		}
		#end
	}

	var logoBl:FlxSprite;
	var gfDance:FlxSprite;
	var danceLeft:Bool = false;
	var titleText:FlxSprite;

    /** Find the project's existing menu sound without assuming a specific asset library.
        Do not download or provision audio here. Keep the public freakyMenu override. */
    function resolveTitleMusic():Dynamic
    {
        var relative = "music/freakyMenu." + Paths.SOUND_EXT;
        var candidates:Array<String> = [freakyMenu, Paths.music("freakyMenu")];
        for (path in candidates) {
            var asset = localMusicAsset(path);
            if (asset != null) {
                if (Std.isOfType(asset, String)) freakyMenu = cast asset;
                return asset;
            }
        }
        var fallback = AssetCatalog.basePath(relative);
        var asset = localMusicAsset(fallback);
        if (asset != null && Std.isOfType(asset, String)) freakyMenu = cast asset;
        return asset;
    }

    function localMusicAsset(path:String):Dynamic
    {
        if (path == null || path == "") return null;
        try {
            if (Assets.exists(path)) return path;
            #if sys
            // Some desktop builds leave music as a normal file instead of an embedded ID.
            var disk = AssetCatalog.diskPath(path);
            if (disk != null) return openfl.media.Sound.fromFile(ModPaths.physicalPath(disk));
            #end
        } catch (error:Dynamic) {
            Logger.warn("Title music asset " + path + ": " + error);
        }
        return null;
    }

    function playTitleMusic():Bool
    {
        try {
            var asset:Dynamic = resolveTitleMusic();
            if (asset == null) {
                Logger.error("Title music not found: " + freakyMenu
                    + " (expected local music/freakyMenu." + Paths.SOUND_EXT + ")");
                return false;
            }
            if (FlxG.sound.music != null) {
                // A gameplay/preview track may still carry an onComplete callback
                // or an old fade tween. Neither should control the new title track.
                FlxG.sound.music.onComplete = null;
                if (FlxG.sound.music.fadeTween != null)
                    FlxG.sound.music.fadeTween.cancel();
            }
            // Never depend on a fade tween to raise a track that starts muted.
            FlxG.sound.playMusic(asset, TITLE_MUSIC_VOLUME, true);
            var music = FlxG.sound.music;
            if (music == null || music.length <= 0) {
                Logger.error("Title music could not be decoded: " + freakyMenu);
                return false;
            }
            music.volume = TITLE_MUSIC_VOLUME;
            music.persist = true;
            titleMusicStarted = true;
            Conductor.songPosition = 0;
            Logger.info("Title music loaded: " + freakyMenu + " | playing=" + music.playing
                + " | length=" + Std.int(music.length) + "ms | volume=" + music.volume
                + " | master=" + FlxG.sound.volume + " | muted=" + FlxG.sound.muted);
            if (FlxG.sound.muted || FlxG.sound.volume <= 0)
                Logger.warn("Title music is loaded, but the master audio is muted or at zero.");
            return true;
        } catch (error:Dynamic) {
            Logger.error("Title music playback failed: " + error);
            return false;
        }
    }

    function ensureTitleMusic():Void
    {
        var music = FlxG.sound.music;
        if (!initialized) Conductor.songPosition = 0;
        if (!initialized || music == null || !music.playing || (!autoMenu && music.volume <= 0.001)) {
            playTitleMusic();
        } else {
            // Preserve a playing menu theme on return rather than restarting it.
            Logger.debug("Title music retained | volume=" + music.volume
                + " | master=" + FlxG.sound.volume + " | muted=" + FlxG.sound.muted);
        }
        // Check a freshly started track once after startup. Do not repeatedly
        // override a mod's intentionally paused music or the user's master mute.
        if (!autoMenu && titleMusicStarted) musicCheckDelay = 0.5;
    }

    function checkTitleMusic(elapsed:Float):Void
    {
        if (musicCheckDelay < 0 || autoMenu || transitioning) return;
        musicCheckDelay -= elapsed;
        if (musicCheckDelay > 0) return;
        musicCheckDelay = -1;
        var music = FlxG.sound.music;
        if (music != null && music.playing && music.volume > 0.001) return;
        if (musicRecoveryAttempted || FlxG.sound.muted || FlxG.sound.volume <= 0) return;
        musicRecoveryAttempted = true;
        Logger.warn("Title music did not stay audible after startup; retrying once.");
        playTitleMusic();
    }

	function startIntro()
	{
        if (introReady) return;
        if (!autoMenu) closedState = false;
        ensureTitleMusic();
        // Clear any BPM timeline left by the last chart and use the title tempo.
        Conductor.clearTempoAutomation();
        Conductor.bpmChangeMap = [];
		Conductor.changeBPM(102);
		persistentUpdate = true;

		var bg:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		// bg.antialiasing = true;
		// bg.setGraphicSize(Std.int(bg.width * 0.6));
		// bg.updateHitbox();
		add(bg);

		logoBl = new FlxSprite(-150, -100);
		logoBl.frames = Paths.getSparrowAtlas('logoBumpin');
		logoBl.antialiasing = true;
		logoBl.animation.addByPrefix('bump', 'logo bumpin', 24);
		logoBl.animation.play('bump');
		logoBl.updateHitbox();
		// logoBl.screenCenter();
		// logoBl.color = FlxColor.BLACK;

		gfDance = new FlxSprite(FlxG.width * 0.4, FlxG.height * 0.07);
		gfDance.frames = Paths.getSparrowAtlas('gfDanceTitle');
		gfDance.animation.addByIndices('danceLeft', 'gfDance', [30, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14], "", 24, false);
		gfDance.animation.addByIndices('danceRight', 'gfDance', [15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29], "", 24, false);
		gfDance.antialiasing = true;
		add(gfDance);
		add(logoBl);

		titleText = new FlxSprite(100, FlxG.height * 0.8);
		titleText.frames = Paths.getSparrowAtlas('titleEnter');
		titleText.animation.addByPrefix('idle', "Press Enter to Begin", 24);
		titleText.animation.addByPrefix('press', "ENTER PRESSED", 24);
		titleText.antialiasing = true;
		titleText.animation.play('idle');
		titleText.updateHitbox();
		// titleText.screenCenter(X);
		add(titleText);

		var logo:FlxSprite = new FlxSprite().loadGraphic(Paths.image('logo'));
		logo.screenCenter();
		logo.antialiasing = true;
		// add(logo);

		// FlxTween.tween(logoBl, {y: logoBl.y + 50}, 0.6, {ease: FlxEase.quadInOut, type: PINGPONG});
		// FlxTween.tween(logo, {y: logoBl.y + 50}, 0.6, {ease: FlxEase.quadInOut, type: PINGPONG, startDelay: 0.1});

		credGroup = new FlxGroup();
		add(credGroup);
		textGroup = new FlxGroup();

		blackScreen = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		credGroup.add(blackScreen);

		credTextShit = new Alphabet(0, 0, "ninjamuffin99\nPhantomArcade\nkawaisprite\nevilsk8er", true);
		credTextShit.screenCenter();

		// credTextShit.alignment = CENTER;

		credTextShit.visible = false;

		ngSpr = new FlxSprite(0, FlxG.height * 0.52).loadGraphic(Paths.image('newgrounds_logo'));
		add(ngSpr);
		ngSpr.visible = false;
		ngSpr.setGraphicSize(Std.int(ngSpr.width * 0.8));
		ngSpr.updateHitbox();
		ngSpr.screenCenter(X);
		ngSpr.antialiasing = true;

		FlxTween.tween(credTextShit, {y: credTextShit.y + 20}, 2.9, {ease: FlxEase.quadInOut, type: PINGPONG});

		FlxG.mouse.visible = false;

		introReady = true;
		if (initialized || autoMenu)
			skipIntro();
		initialized = true;

		// credGroup.add(credTextShit);
	}

	function getIntroTextShit():Array<Array<String>>
	{
		var fullText:String = Assets.getText(Paths.txt('introText'));

		var firstArray:Array<String> = fullText.split('\n');
		var swagGoodArray:Array<Array<String>> = [];

		for (i in firstArray)
		{
			swagGoodArray.push(i.split('--'));
		}

		return swagGoodArray;
	}

	var transitioning:Bool = false;

	override public function draw():Void {
		if (!autoMenu) super.draw();
	}

	override function update(elapsed:Float)
	{
		// MusicBeatState may receive beats while the delayed title assets aren't ready.
		// Ignore title-specific input until all sprites exist.
		if (!introReady) {
			super.update(elapsed);
			return;
		}
		if (autoMenu) {
			if (!transitioning) {
				transitioning = true;
				closedState = true;
				system.MenuRouter.open(this);
			} else {
				// Mod update callbacks and timers may finish an asynchronous route.
				super.update(elapsed);
			}
			return;
		}

        checkTitleMusic(elapsed);
        if (FlxG.sound.music != null && FlxG.sound.music.playing)
            Conductor.songPosition = FlxG.sound.music.time;
        else
            // Even if a local audio file is missing, the title intro can finish.
            Conductor.songPosition += elapsed * 1000;
		// FlxG.watch.addQuick('amp', FlxG.sound.music.amplitude);

		if (FlxG.keys.justPressed.F)
		{
			FlxG.fullscreen = !FlxG.fullscreen;
		}

		var pressedEnter:Bool = FlxG.keys.justPressed.ENTER;

		#if mobile
		for (touch in FlxG.touches.list)
		{
			if (touch.justPressed)
			{
				pressedEnter = true;
			}
		}
		#end

		if (pressedEnter && !transitioning && skippedIntro)
		{
			titleText.animation.play('press');

			FlxG.sound.play(Paths.sound('confirmMenu'), 0.7);

			transitioning = true;
			// FlxG.sound.music.stop();

			new FlxTimer().start(0.18, function(tmr:FlxTimer)
			{
				system.MenuRouter.open(this);
				closedState = true;
			});
			// FlxG.sound.play(Paths.music('titleShoot'), 0.7);
		}

		if (pressedEnter && !skippedIntro)
		{
			skipIntro();
		}

		super.update(elapsed);
	}

	function createCoolText(textArray:Array<String>)
	{
		for (i in 0...textArray.length)
		{
			var money:Alphabet = new Alphabet(0, 0, textArray[i], true, false);
			money.screenCenter(X);
			money.y += (i * 60) + 200;
			credGroup.add(money);
			textGroup.add(money);
		}
	}

	function addMoreText(text:String)
	{
		var coolText:Alphabet = new Alphabet(0, 0, text, true, false);
		coolText.screenCenter(X);
		coolText.y += (textGroup.length * 60) + 200;
		credGroup.add(coolText);
		textGroup.add(coolText);
	}

	function deleteCoolText()
	{
		while (textGroup.members.length > 0)
		{
			credGroup.remove(textGroup.members[0], true);
			textGroup.remove(textGroup.members[0], true);
		}
	}

	public static var closedState:Bool = false;

	override function beatHit()
	{
		if (!introReady || logoBl == null || gfDance == null) return;
		super.beatHit();

		logoBl.animation.play('bump');
		danceLeft = !danceLeft;

		if (danceLeft)
			gfDance.animation.play('danceRight');
		else
			gfDance.animation.play('danceLeft');

		FlxG.log.add(curBeat);

		if (!closedState && !skippedIntro) {
			switch (curBeat)
			{
				case 1:
					createCoolText(['ninjamuffin99', 'phantomArcade', 'kawaisprite', 'evilsk8er']);
				// credTextShit.visible = true;
				case 3:
					addMoreText('present');
				// credTextShit.text += '\npresent...';
				// credTextShit.addText();
				case 4:
					deleteCoolText();
				// credTextShit.visible = false;
				// credTextShit.text = 'In association \nwith';
				// credTextShit.screenCenter();
				case 5:
					createCoolText(['In association', 'with']);
				case 7:
					addMoreText('newgrounds');
					ngSpr.visible = true;
				// credTextShit.text += '\nNewgrounds';
				case 8:
					deleteCoolText();
					ngSpr.visible = false;
				// credTextShit.visible = false;
	
				// credTextShit.text = 'Shoutouts Tom Fulp';
				// credTextShit.screenCenter();
				case 9:
					createCoolText([curWacky[0]]);
				// credTextShit.visible = true;
				case 11:
					addMoreText(curWacky[1]);
				// credTextShit.text += '\nlmao';
				case 12:
					deleteCoolText();
				// credTextShit.visible = false;
				// credTextShit.text = "Friday";
				// credTextShit.screenCenter();
				case 13:
					addMoreText('Friday');
				// credTextShit.visible = true;
				case 14:
					addMoreText('Night');
				// credTextShit.text += '\nNight';
				case 15:
					addMoreText('Funkin'); // credTextShit.text += '\nFunkin';
	
				case 16:
					skipIntro();
			}
	    }
	}

	var skippedIntro:Bool = false;

	function skipIntro():Void
	{
		if (!skippedIntro)
		{
			remove(ngSpr);

			if (!autoMenu && Config.flashingMenu) FlxG.camera.flash(FlxColor.WHITE, 0.18);
			remove(credGroup);
			skippedIntro = true;
		}
	}
}
