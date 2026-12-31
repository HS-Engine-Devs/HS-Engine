package states;

import openfl.Lib;
import haxe.Json;
import openfl.utils.Assets;
#if desktop
import system.Discord.DiscordClient;
#end
import flixel.FlxG;
import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.group.FlxGroup;
import flixel.math.FlxMath;
import flixel.text.FlxText;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import lime.net.curl.CURLCode;

using StringTools;

class StoryMenuState extends MusicBeatState
{
	var scoreText:FlxText;
	var weekData:Array<Dynamic> = [];
	var curDifficulty:Int = 1;
	var weekCharacters:Array<Dynamic> = [];
	var weekNames:Array<String> = [];
	var weekTextures:Array<String> = [];
	var weekDifficulties:Array<Dynamic> = [];
	var weekColors:Array<String> = [];
	var txtWeekTitle:FlxText;
	var yellowBG:FlxSprite;
	var colorTween:FlxTween;
	var curWeek:Int = 0;
	var txtTracklist:FlxText;
	var grpWeekText:FlxTypedGroup<MenuItem>;

	// Each banner gets its own measured row height. One shared scroll value
	// preserves the spacing between rows throughout every transition.
	static inline var WEEK_ROW_GAP:Float = 24;
	static inline var WEEK_MIN_STEP:Float = 120;
	static inline var WEEK_SCROLL_SPEED:Float = 11.2;
	var weekRowOffsets:Array<Float> = [];
	var weekListTop:Float = 480;
	var weekScrollY:Float = 0;
	var weekScrollTarget:Float = 0;
	var grpWeekCharacters:FlxTypedGroup<MenuCharacter>;
	var grpLocks:FlxTypedGroup<FlxSprite>;
	var difficultySelectors:FlxGroup;
	var sprDifficulty:StoryDiffSprite;
	var leftArrow:FlxSprite;
	var rightArrow:FlxSprite;

	public var selectedDifficulty:String = "";

	override function create()
	{
		// Story Menu owns its full-screen, opaque black camera.
		// Editor previews use dark-blue backgrounds and separate cameras.
		var storyCamera = new FlxCamera(0, 0, FlxG.width, FlxG.height, 1);
		FlxG.cameras.reset(storyCamera);
		storyCamera.bgColor = FlxColor.BLACK;
		FlxCamera.defaultCameras = [storyCamera];
		readWeekFile();


		if (FlxG.sound.music != null)
		{
			if (!FlxG.sound.music.playing)
				FlxG.sound.playMusic(TitleState.freakyMenu);
		}

		persistentUpdate = persistentDraw = true;

		scoreText = new FlxText(10, 10, 0, "SCORE: 49324858", 36);
		scoreText.setFormat("VCR OSD Mono", 32);

		txtWeekTitle = new FlxText(FlxG.width * 0.7, 10, 0, "", 32);
		txtWeekTitle.setFormat("VCR OSD Mono", 32, FlxColor.WHITE, RIGHT);
		txtWeekTitle.alpha = 0.7;

		var rankText:FlxText = new FlxText(0, 10);
		rankText.text = 'RANK: GREAT';
		rankText.setFormat(Paths.font("vcr.ttf"), 32);
		rankText.size = scoreText.size;
		rankText.screenCenter(X);

		var ui_tex = Paths.getSparrowAtlas('campaign_menu_UI_assets');

		yellowBG = new FlxSprite(0, 56).makeGraphic(FlxG.width, 386, FlxColor.WHITE, true);
		yellowBG.color = 0xFFF9CF51;

		var co = 0xFFF9CF51;
		if (weekColors[curWeek] != null) {
			var c = FlxColor.fromString(weekColors[curWeek]);
			if (c != null) co = c;
		}
		yellowBG.color = co;

		grpWeekText = new FlxTypedGroup<MenuItem>();
		add(grpWeekText);

		var blackBarThingie:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, 56, FlxColor.BLACK);
		add(blackBarThingie);

		grpWeekCharacters = new FlxTypedGroup<MenuCharacter>();

		grpLocks = new FlxTypedGroup<FlxSprite>();
		add(grpLocks);

		Logger.info("Story week catalog loaded: " + weekData.length + " weeks");
		
		#if desktop
		// Updating Discord Rich Presence
		DiscordClient.changePresence("In the Menus", null);
		#end

		weekListTop = yellowBG.y + yellowBG.height + 38;
		var nextOffset:Float = 0;
		var maxBannerWidth:Float = Math.max(1, FlxG.width - 40);
		var maxBannerHeight:Float = Math.max(1, FlxG.height - weekListTop - 12);
		for (i in 0...weekData.length)
		{
			var weekThing:MenuItem = new MenuItem(0, weekListTop + nextOffset, weekTextures[i]);
			weekThing.fitBanner(maxBannerWidth, maxBannerHeight);
			weekThing.x = (FlxG.width - weekThing.week.width) / 2;
			weekThing.targetY = i;
			weekRowOffsets.push(nextOffset);
			grpWeekText.add(weekThing);
			weekThing.antialiasing = true;

			// The gap is measured from the bottom of the current image,
			// so a short banner after a tall one cannot overlap it.
			nextOffset += Math.max(WEEK_MIN_STEP, weekThing.week.height + WEEK_ROW_GAP);
		}


		for (char in 0...3)
		{
			var weekCharacterThing:MenuCharacter = new MenuCharacter((FlxG.width * 0.25) * (1 + char) - 150, weekCharacters[curWeek][char]);
			weekCharacterThing.y += 70;
			grpWeekCharacters.add(weekCharacterThing);
		}

		difficultySelectors = new FlxGroup();
		add(difficultySelectors);


		leftArrow = new FlxSprite(grpWeekText.members[0].x + grpWeekText.members[0].week.width + 10, weekListTop + 10);
		leftArrow.frames = ui_tex;
		leftArrow.animation.addByPrefix('idle', "arrow left");
		leftArrow.animation.addByPrefix('press', "arrow push left");
		leftArrow.animation.play('idle');
		difficultySelectors.add(leftArrow);

		sprDifficulty = new StoryDiffSprite(leftArrow.x + 130, leftArrow.y + 10, "normal");
		difficultySelectors.add(sprDifficulty);

		rightArrow = new FlxSprite(leftArrow.x + 376, leftArrow.y);
		rightArrow.frames = ui_tex;
		rightArrow.animation.addByPrefix('idle', 'arrow right');
		rightArrow.animation.addByPrefix('press', "arrow push right", 24, false);
		rightArrow.animation.play('idle');
		difficultySelectors.add(rightArrow);


		add(yellowBG);
		add(grpWeekCharacters);

		txtTracklist = new FlxText(FlxG.width * 0.05, yellowBG.x + yellowBG.height + 100, 0, "Tracks", 32);
		txtTracklist.alignment = CENTER;
		txtTracklist.font = rankText.font;
		txtTracklist.color = 0xFFe55777;
		add(txtTracklist);
		// add(rankText);
		add(scoreText);
		add(txtWeekTitle);

		// changeWeek sets the difficulty list and refreshes the track list.
		changeWeek();
		changeDifficulty();

		Logger.success("Story menu ready; current week=" + weekNames[curWeek]);

		super.create();
	}

	override function update(elapsed:Float)
	{
		// scoreText.setFormat('VCR OSD Mono', 32);
		lerpScore = Math.floor(FlxMath.lerp(lerpScore, intendedScore, 0.5));

		scoreText.text = "WEEK SCORE:" + lerpScore;

		txtWeekTitle.text = weekNames[curWeek].toUpperCase();
		txtWeekTitle.x = FlxG.width - (txtWeekTitle.width + 10);

		// FlxG.watch.addQuick('font', scoreText.font);

		if (!movedBack && !system.StateTransition.isBusy())
		{
			if (!selectedWeek)
			{
				if (controls.UP_P)
				{
					FlxG.sound.play(Paths.sound('scrollMenu'));
					changeWeek(-1);
					changeDifficulty();
				}

				if (controls.DOWN_P)
				{
					FlxG.sound.play(Paths.sound('scrollMenu'));
					changeWeek(1);
					changeDifficulty();
				}

				if (controls.RIGHT)
					rightArrow.animation.play('press')
				else
					rightArrow.animation.play('idle');

				if (controls.LEFT)
					leftArrow.animation.play('press');
				else
					leftArrow.animation.play('idle');

				if (controls.RIGHT_P) {
					sprDifficulty.doTween();
					changeDifficulty(1);
				} else if (controls.LEFT_P) {
					sprDifficulty.doTween();
					changeDifficulty(-1);
				}
			}

			if (controls.ACCEPT)
			{
				selectWeek();
			}
		}

		if (controls.BACK && !movedBack && !selectedWeek && !system.StateTransition.isBusy())
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			movedBack = true;
			system.MenuRouter.open(this);
			return;
		}

		updateWeekScroll(elapsed);
		super.update(elapsed);
	}

	function updateWeekScroll(elapsed:Float):Void
	{
		// Frame-rate-independent equivalent of the previous smooth scroll.
		var blend:Float = 1 - Math.exp(-WEEK_SCROLL_SPEED * Math.max(0, elapsed));
		weekScrollY = FlxMath.lerp(weekScrollY, weekScrollTarget, blend);
		if (Math.abs(weekScrollTarget - weekScrollY) < 0.05)
			weekScrollY = weekScrollTarget;

		for (i in 0...grpWeekText.members.length)
		{
			var item = grpWeekText.members[i];
			if (item != null)
				item.y = weekListTop + weekRowOffsets[i] - weekScrollY;
		}

		grpLocks.forEach(function(lock:FlxSprite)
		{
			if (lock.ID >= 0 && lock.ID < grpWeekText.members.length && grpWeekText.members[lock.ID] != null)
				lock.y = grpWeekText.members[lock.ID].y;
		});
	}

	var movedBack:Bool = false;
	var selectedWeek:Bool = false;
	var stopspamming:Bool = false;

	function selectWeek()
	{
		// if (weekUnlocked[curWeek])
		{
			if (stopspamming == false)
			{
				FlxG.sound.play(Paths.sound('confirmMenu'));

				grpWeekText.members[curWeek].startFlashing();
				if(grpWeekCharacters.members[1].character != '') grpWeekCharacters.members[1].animation.play('confirm');
				stopspamming = true;
			}

			PlayState.storyPlaylist = weekData[curWeek];
			PlayState.isStoryMode = true;
			selectedWeek = true;

			var diffic = CoolUtil.songDifficulties[curDifficulty];
			var poop:String = Highscore.formatSong(PlayState.storyPlaylist[0].toLowerCase(), diffic);

			Logger.info("Story launch: " + weekNames[curWeek] + " / " + diffic + " (" + PlayState.storyPlaylist.length + " songs, first chart=" + poop + ")");

			PlayState.storyDifficultyText = CoolUtil.songDifficulties[curDifficulty];

			PlayState.SONG = Song.loadFromJson(poop, PlayState.storyPlaylist[0].toLowerCase());
			PlayState.storyWeek = curWeek;
			PlayState.storyDifficultyText = diffic.toUpperCase();
			PlayState.campaignScore = 0;
			new FlxTimer().start(1, function(tmr:FlxTimer)
			{
				LoadingState.loadAndSwitchState(new PlayState(), true);
			});
		}
	}

	function changeDifficulty(change:Int = 0):Void
	{
		curDifficulty = FlxMath.wrap(curDifficulty + change, 0, CoolUtil.songDifficulties.length - 1);

		var diff:String = CoolUtil.songDifficulties[curDifficulty].toLowerCase().trim();
		Logger.debug("Story difficulty: " + diff);

		sprDifficulty.changeDiff(diff);

		sprDifficulty.x = leftArrow.x + 60;
		sprDifficulty.x += (308 - sprDifficulty.width) / 3;

		#if !switch
		intendedScore = Highscore.getWeekScore(curWeek, diff);
		#end

		selectedDifficulty = CoolUtil.songDifficulties[curDifficulty];
	}

	var lerpScore:Int = 0;
	var intendedScore:Int = 0;

	function changeWeek(change:Int = 0):Void
	{
		curWeek += change;

		if (curWeek >= weekData.length)
			curWeek = 0;
		if (curWeek < 0)
			curWeek = weekData.length - 1;

		weekScrollTarget = weekRowOffsets[curWeek];

		for (i in 0...grpWeekText.members.length)
		{
			var item = grpWeekText.members[i];
			if (item == null) continue;
			item.targetY = i - curWeek;
			item.alpha = i == curWeek ? 1 : 0.6;
		}

		if (weekDifficulties[curWeek] != null){
			if (weekDifficulties[curWeek].length > 0)
				CoolUtil.songDifficulties = weekDifficulties[curWeek];
			else
				CoolUtil.songDifficulties = CoolUtil.defaultDifficulties;
		} else{
			CoolUtil.songDifficulties = CoolUtil.defaultDifficulties;
		}

		// Different weeks can expose different numbers of difficulties.
		curDifficulty = Std.int(Math.max(0, Math.min(curDifficulty, CoolUtil.songDifficulties.length - 1)));
		var diff:String = CoolUtil.songDifficulties[curDifficulty].toLowerCase().trim();
		sprDifficulty.changeDiff(diff);

	    FlxTween.cancelTweensOf(yellowBG);

		if (colorTween != null) colorTween.cancel();
		var co = 0xFFF9CF51;
		if (weekColors[curWeek] != null) {
			var c = FlxColor.fromString(weekColors[curWeek]);
			if (c != null) co = c;
		}
		colorTween = FlxTween.color(yellowBG, 0.8, yellowBG.color, co, {ease : FlxEase.quintOut});

		updateText();
	}

	function updateText()
	{
		txtTracklist.text = "Tracks\n";

		for (i in 0...grpWeekCharacters.length) {
			grpWeekCharacters.members[i].changeCharacter(weekCharacters[curWeek][i]);
		}

		var stringThing:Array<String> = weekData[curWeek];

		for (i in stringThing)
		{
			txtTracklist.text += "\n" + i;
		}

		txtTracklist.text += "\n";

		txtTracklist.text = txtTracklist.text.toUpperCase();

		txtTracklist.screenCenter(X);
		txtTracklist.x -= FlxG.width * 0.35;

		#if !switch
		var diff:String = CoolUtil.songDifficulties[curDifficulty].toLowerCase().trim();
		intendedScore = Highscore.getWeekScore(curWeek, diff);
		#end
	}

	public function addWeek(weekDataDef:WeekData) {
		weekNames.push(weekDataDef.name);
		weekTextures.push(weekDataDef.texture);
		weekData.push(weekDataDef.songs);
		weekCharacters.push(weekDataDef.characters);
		weekDifficulties.push(weekDataDef.difficulties);
		weekColors.push(weekDataDef.color);
	}

	public function readWeekFile() {
		var weeks = Json.parse(Assets.getText(Paths.json('weeks/weeks'))).weeks;
		for (i in 0...weeks.length) {
			addWeek(cast weeks[i]);
		}

        #if sys
		for (modFolder in ModPaths.getModFolders()) {
			if (modFolder.enabled) {
				var modFolderPath:String = ModPaths.modPath(modFolder.folder, 'data/weeks');
				if (ModPaths.isDirectory(modFolderPath)) {
					for (weekJson in ModPaths.readDirectory(modFolderPath)) {
						if (weekJson != null && weekJson.endsWith('.json')) {
							var jsonContent:String = ModPaths.readContent(ModPaths.modPath(modFolder.folder, 'data/weeks/' + weekJson));
							var weekData:Dynamic = Json.parse(jsonContent);
							addWeek(weekData);
						}
					}
				}
			}
		}
		#end
	}
}

typedef WeekData = {
	var name:String;
	var texture:String;
	var songs:Array<String>;
	var characters:Array<String>;
	var difficulties:Array<String>;
	var ?color:String;
}
