package states;

import openfl.filters.BlurFilter;
#if desktop
import system.Discord.DiscordClient;
#end
import game.NoteSplash;
import game.StrumVisuals;
import game.ModifierManager;
import game.ModifierStrum;
import game.SustainMath;
import game.SingAnimationTiming;
import game.CameraMotion;
import game.CameraCinematics;
import game.CameraCinematicOverlay;
import game.GhostTapInput;
import game.NoteBehaviorRegistry;
import game.NativeNoteActions;
import game.TiledSkyBackdrop;
import system.EventDuration;
import system.CutsceneSession;
import system.Section.SwagSection;
import system.Song.SwagSong;
import shaders.WiggleEffect.WiggleEffectType;
import flixel.FlxBasic;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxGame;
import flixel.FlxObject;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.FlxSubState;
import flixel.math.FlxAngle;
import flixel.addons.display.FlxBackdrop;
import flixel.addons.display.FlxGridOverlay;
import flixel.addons.effects.FlxTrail;
import flixel.addons.effects.FlxTrailArea;
import flixel.addons.effects.chainable.FlxEffectSprite;
import flixel.addons.effects.chainable.FlxWaveEffect;
import flixel.addons.transition.FlxTransitionableState;
import flixel.graphics.atlas.FlxAtlas;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.math.FlxMath;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import flixel.system.FlxSound;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.ui.FlxBar;
import flixel.util.FlxCollision;
import flixel.util.FlxColor;
import flixel.util.FlxSort;
import flixel.util.FlxStringUtil;
import flixel.util.FlxTimer;
import haxe.Json;
import lime.utils.Assets;
import openfl.display.BlendMode;
import openfl.display.StageQuality;
import openfl.filters.ShaderFilter;
import flash.media.Sound;

#if VIDEOS
import hxvlc.flixel.FlxVideo;
#end

using StringTools;

class PlayState extends MusicBeatState
{
	public static var instance:PlayState = null;

	public static var curStage:String = '';
	public static var SONG:SwagSong;
	public static var isStoryMode:Bool = false;
	public static var storyWeek:Int = 0;
	public static var storyPlaylist:Array<String> = [];
	public static var deathCounter:Int = 0;

    // Per-instance test session: normal Freeplay/Story construction never inherits it.
    public var chartTestMode(default, null):Bool = false;
    // Keep the origin of this attempt separate from the pause-menu mode.
    // Turning the mode off cannot make a partially seeked chart score valid.
    private var startedInChartEditor:Bool = false;
    public var chartTestLength(default, null):Float = 0;
    private var chartSeekStart:Float = -1;
    private var chartSeekAudioPending:Bool = false;
    private var chartSeekAudioTarget:Float = 0;
    private var chartSeekAudioWait:Float = 0;
    private var chartSeekAudioRetried:Bool = false;

    // Replay the authored chart/script history without running gameplay.
    public var isChartSeeking(default, null):Bool = false;
    public var chartSeekTarget(default, null):Float = 0;
    private var chartSeekRestoreReady:Bool = false;
    private var automationTimeline:states.editors.charting.ChartTimeline;
    private var meterChart:Bool = false;
    private var seekReplayTimeline:states.editors.charting.ChartTimeline;
    private var seekReplayEvents:Array<ChartEvent> = [];
    private var seekReplayEventIndex:Int = 0;
    private var seekReplayStep:Int = 1;
    private var seekReplayTime:Float = 0;
    private var seekReplaySection:Int = -1;
    private var seekReplayEffects:Array<ChartEvent> = [];
    private var seekManagersSuspended:Bool = false;
    private var seekTweenManagerWasActive:Bool = true;
    private var seekTimerManagerWasActive:Bool = true;
    #if sys
    private var seekStepScripts:Array<ModScripts> = [];
    #end

    public function isPreparingChartSeek():Bool {
        return chartTestMode && chartSeekStart >= 0 && !chartSeekRestoreReady;
    }

    public function new(chartTestMode:Bool = false, seekTime:Float = -1, testLength:Float = 0) {
        super();
        this.chartTestMode = chartTestMode;
        startedInChartEditor = chartTestMode;
        chartTestLength = Math.max(0, testLength);
        chartSeekStart = chartTestMode && seekTime >= 0 ? Math.max(0, Math.min(seekTime, Math.max(0, testLength - 1))) : -1;
    }

    public function newChartTest(seekTime:Float = -1):PlayState {
        return new PlayState(true, seekTime, chartTestLength);
    }

    /** Leave editor testing without rebuilding the scene or changing the playhead.
        Only the pause/exit rules change; this attempt keeps its safe audio clock. */
    public function disableChartMode():Bool {
        if (!chartTestMode || !paused || leavingForSong || chartSeekStart >= 0 || chartSeekAudioPending)
            return false;

        chartTestMode = false;
        isStoryMode = false;

        Logger.log("Chart mode disabled at " + Conductor.songPosition + " ms");
        return true;
    }

    public function stopChartTestAudio():Void {
        if (!chartTestMode) return;
        chartSeekAudioPending = false;
        chartSeekStart = -1;
        if (isChartSeeking) {
            // Cancelling/error during reconstruction must not resume delayed
            // historic callbacks in an outgoing state.
            FlxTween.globalManager.clear();
            FlxTimer.globalManager.clear();
        }
        finishChartSeekManagers();
        if (FlxG.sound.music != null) {
            FlxG.sound.music.onComplete = null;
            FlxG.sound.music.stop();
        }
        if (vocals != null) vocals.stop();
    }

    public function returnToChartEditor():Void {
        if (!chartTestMode) return;
        deathCounter = 0;
        seenCutscene = false;
        leavingForSong = true;
        stopChartTestAudio();
        system.StateTransition.switchTo(new states.editors.charting.ChartingEditorState(true));
    }

	var halloweenLevel:Bool = false;

	public var vocals:FlxSound;

	public var dad:Character;
	public var gf:Character;
	public var boyfriend:Boyfriend;
    // Song-time endpoint of successfully hit holds; autoplay has no held keys.
    var playerHoldEndMs:Float = -1;
    var missPressThisFrame:Bool = false;
    var noteBehaviors:NoteBehaviorRegistry<Note> = new NoteBehaviorRegistry<Note>();
    var nativeNoteActions:NativeNoteActions = new NativeNoteActions();
    var nativeNoteSounds:Map<String, Sound> = new Map();
    // Live rhythm-combat state, indexed by side: 0 = player, 1 = opponent.
    // Timestamps use the song clock, so a pause cannot burn the window.
    var combatAttackVariant:Array<Int> = [0, 0];
    var combatCounterUntil:Array<Float> = [-1, -1];
    var combatChargeUntil:Array<Float> = [-1, -1];
    // Track the actual played animation (including compatibility aliases),
    // rather than assuming all valid combat animations start with "combat".
    var combatActivePoses:Map<Character, String> = new Map();
    var combatPoseReports:Map<String, Bool> = new Map();
    var combatPhaseReports:Map<String, Bool> = new Map();
    var combatLastHeadTime:Float = -1;
    var combatFinalLocked:Bool = false;

	public var boyfriendGroup:FlxTypedGroup<Boyfriend>;
	public var dadGroup:FlxTypedGroup<Character>;
	public var gfGroup:FlxTypedGroup<Character>;

	#if (haxe >= "4.0.0")
	public var boyfriendMap:Map<String, Boyfriend> = new Map();
	public var dadMap:Map<String, Character> = new Map();
	public var gfMap:Map<String, Character> = new Map();
	#else
	public var boyfriendMap:Map<String, Boyfriend> = new Map<String, Boyfriend>();
	public var dadMap:Map<String, Character> = new Map<String, Character>();
	public var gfMap:Map<String, Character> = new Map<String, Character>();
	#end

	public var notes:FlxTypedGroup<Note>;
    public var modifierManager(default,null):ModifierManager = new ModifierManager();

    public function setModifier(name:String,value:Float,side:String="player",lane:Int=-1):Bool
        return modifierManager.set(name,value,side,lane,Conductor.songPosition);
    public function tweenModifier(name:String,value:Float,duration:Float=0.5,ease:String="linear",side:String="player",lane:Int=-1):Bool
        return modifierManager.tween(name,value,duration,ease,side,lane,Conductor.songPosition);
    public function getModifier(name:String,side:String="player",lane:Int=0):Float
        return modifierManager.get(name,side,lane,Conductor.songPosition);
    public function clearModifiers(side:String="both",lane:Int=-1,?name:String):Bool
        return modifierManager.clear(side,lane,name);

    function updateModifierFrames():Void {
        if (!modifierManager.used) return;
        var time=Conductor.songPosition;
        var step:Float=time/Math.max(1,Conductor.stepCrochet);
        if (Conductor.tempoMap!=null) step=Conductor.tempoMap.stepAt(time);
        else for (change in Conductor.bpmChangeMap)
            if (change.songTime<=time) step=change.stepTime+(time-change.songTime)/(15000/change.bpm);
        modifierManager.update(time,step/4,Config.downScroll,FlxG.height,Note.swagWidth);
    }

	public var unspawnNotes:Array<Note> = [];
    public var noteSkin(default, null):game.NoteSkin;
    var initialNoteSkin:game.NoteSkin;

    /** HScript and chart events use one visual-only API. */
    public function changeNoteSkin(id:String):Bool {
        var next:game.NoteSkin = null;
        if (game.NoteSkin.isReset(id)) next = initialNoteSkin;
        else if (!game.NoteSkin.isVanilla(id)) {
            next = game.NoteSkin.load(id);
            if (next == null) {
                Logger.warn("Change Noteskin failed for '" + id + "'; keeping "
                    + (noteSkin == null ? "vanilla" : noteSkin.id));
                return false;
            }
        }
        if (noteSkin == next) return true;
        noteSkin = next;
        if (strumLineNotes != null) strumLineNotes.forEach(function(spr:FlxSprite) {
            StrumVisuals.applySkin(spr, spr.ID, curStage, noteSkin);
            if (Std.isOfType(spr,ModifierStrum)) (cast spr:ModifierStrum).customSkin=noteSkin!=null;
            #if sys
            system.python.PythonScript.refreshStrumScale(spr);
            #end
        });
        if (notes != null) notes.forEachAlive(function(note:Note) note.applyNoteSkin(noteSkin));
        // Pending notes are updated as they spawn, not all at once.
        Logger.info("Noteskin changed: " + (noteSkin == null ? "vanilla" : noteSkin.id));
        return true;
    }

	public var strumLine:FlxSprite;
	public var curSection:Int = 0;

	public var camFollow:FlxPoint;
	public var camFollowPos:FlxObject;

	private static var prevCamFollow:FlxPoint;
	private static var prevCamFollowPos:FlxObject;

    public var isCameraOnForcedPos:Bool = false;

	public var strumLineNotes:FlxTypedGroup<FlxSprite>;
	public var playerStrums:FlxTypedGroup<FlxSprite>;
	public var dadStrums:FlxTypedGroup<FlxSprite>;

    public var bigSplashy:NoteSplash;

	public var camZooming:Bool = false;
	public var curSong:String = "";

	public var goToStory:Bool = true;
	public var goToGame:Bool = true;
	public var goToGameOver:Bool = true;
	public var goToPause:Bool = true;
	public var goToFreeplay:Bool = true;

	public var gfSpeed:Int = 1;
	public var health:Float = 1;
	public var combo:Int = 0;

	public var healthBarBG:FlxSprite;
	public var healthBar:FlxBar;

	public var generatedMusic:Bool = false;
	public var startingSong:Bool = false;

	public var iconP1:HealthIcon;
	public var iconP2:HealthIcon;

	public var camHUD:FlxCamera;
	public var camGame:FlxCamera;
	public var camOther:FlxCamera;

	public var cameraSpeed:Float = 1;
    public var cameraZoomSpeed:Float = 1;
    public var cameraFocusMode(default, null):String = "auto";

    var cinematicCamera:CameraCinematics = new CameraCinematics();
    var cinematicOverlay:CameraCinematicOverlay = new CameraCinematicOverlay();

    var cameraFocusedCharacter:Character;
    var cameraCenterReady:Bool = false;
    var cameraAnchorX:Float = 0;
    var cameraAnchorY:Float = 0;
    var cameraSnapshotReady:Bool = false;
    var cameraLastX:Float = 0;
    var cameraLastY:Float = 0;
    var cameraLastTargetX:Float = 0;
    var cameraLastTargetY:Float = 0;
    var cameraManualPosition:Bool = false;

	public var introSoundsSuffix:String = '';
	// public var noteSkinPath:String = 'NOTE_assets';
	public var noteSplashesPath:String = 'noteSplashes';

	public var accuracy:Float;

	public var botplayTxt:FlxText;

    public var camPos:FlxPoint;

	var stageBg:FlxSprite;
	var stageFront:FlxSprite;
    var stageCurtains:FlxSprite;

	var halloweenBG:FlxSprite;
	var isHalloween:Bool = false;

	var phillyCityLights:FlxTypedGroup<FlxSprite>;
	var phillyTrain:FlxSprite;
	var trainSound:FlxSound;

	var limo:FlxSprite;
	var grpLimoDancers:FlxTypedGroup<BackgroundDancer>;
	var fastCar:FlxSprite;

	var upperBoppers:FlxSprite;
	var bottomBoppers:FlxSprite;
	var santa:FlxSprite;

	var bgGirls:BackgroundGirls;
	var wiggleShit:WiggleEffect = new WiggleEffect();

	var foregroundSprites:FlxTypedGroup<BGSprite>;
	var tankmanRun:FlxTypedGroup<TankmenBG>;
	var tankWatchtower:BGSprite;
	var tankGround:BGSprite;

	var talking:Bool = true;

	var rainShader:shaders.RainShader;
	var rainInensityEnd:Float = 0;
    var rainIntensityTween:FlxTween;
    var rainIntensityExplicit:Bool = false;
    var rainSpeedTween:FlxTween;

	var dimSprite:FlxSprite;
	var kickedCan:AtlasSprite;
	var characterGlow:FlxSprite;

	var phillyTraffic:FlxSprite;
	var phillyCars:FlxSprite;
	var phillyCarsBack:FlxSprite;

	var lightsStop:Bool = false;
	var lastChange:Int = 0;
	var changeInterval:Int = 8;

	var carWaiting:Bool = false;
	var carInterruptable:Bool = true;
	var car2Interruptable:Bool = true;

	var scrollingSkyAdd:FlxSprite;
	var streetBlurMultiply:FlxSprite;
	var additionalLighten:FlxSprite;
	var lightning:FlxSprite;

	var lightningSound:FlxSound = new FlxSound();
	var unpauseSoundCheck:Bool = false;

	var lightningTimer:Float = 3;
	var lightningActive:Bool = true;
    var lightningTweens:Array<FlxTween> = [];

	var abot:ABot;
	var abotLookDir:Bool = false;

	var finishedShooting:Bool = false;

	public var songScore:Int = 0;
	public var songMisses:Int = 0;
	public var scoreTxt:FlxText;

	public static var campaignScore:Int = 0;
	public static var seenCutscene:Bool = false;

	public var defaultCamZoom:Float = 1.05;

	// how big to stretch the pixel art assets
	public static var daPixelZoom:Float = 6;

	public var inCutscene:Bool = false;

	public var gfVersion:String = 'gf';

	public var dadIsBetter:Bool = false;

	public var songHits:Int = 0;
	public var totalPlayed:Int = 0;

	#if sys
	public var scripts:Array<ModScripts> = [];
	#end

	public var foreground:FlxTypedGroup<FlxSprite>;

    public var dialogueFile:Array<String> = [];

	public static var storyDifficultyText:String = "";

	var songEvents:Array<ChartEvent> = [];

	#if desktop
	// Discord RPC variables
	var iconRPC:String = "";
	var songLength:Float = 0;
	var detailsText:String = "";
	var detailsPausedText:String = "";
	#end

	override public function create()
	{
		instance = this;
        if (chartTestMode) {
            isStoryMode = false;
            startOnTime = 0;
            tankmangood = 0;
            if (chartSeekStart >= 0) Logger.log("Chart seek: creating PlayState at " + chartSeekStart + " ms");
        }

		if (FlxG.sound.music != null) {
            if (chartTestMode) FlxG.sound.music.onComplete = null;
			FlxG.sound.music.stop();
        }

        if (SONG == null) SONG = Song.loadFromJson('tutorial', 'tutorial');
        game.NoteSkin.beginSession();
        songEvents = [];
        if (SONG.events != null) {
            for (event in SONG.events) {
                if (event != null && event.event != null && Math.isFinite(event.strumtime))
                    songEvents.push(event);
            }
        }
        var orderedEvents = [for (i in 0...songEvents.length) {event: songEvents[i], index: i}];
        orderedEvents.sort(function(a, b) {
            var byTime = Reflect.compare(a.event.strumtime, b.event.strumtime);
            return byTime == 0 ? Reflect.compare(a.index, b.index) : byTime;
        });
        songEvents = [for (entry in orderedEvents) entry.event];

		// var gameCam:FlxCamera = FlxG.camera;
		camGame = new FlxCamera();
		camHUD = new FlxCamera();
		camOther = new FlxCamera();
		camHUD.bgColor.alpha = 0;
		camOther.bgColor.alpha = 0;

		FlxG.cameras.reset(camGame);
		FlxG.cameras.add(camHUD);
		FlxG.cameras.add(camOther);

		FlxCamera.defaultCameras = [camGame];

		persistentUpdate = true;
		persistentDraw = true;


		Logger.info("Preparing " + SONG.song + " / " + storyDifficultyText + " | BPM=" + SONG.bpm
			+ " | mode=" + (chartTestMode ? "CHART TEST" : isStoryMode ? "STORY" : "FREEPLAY")
			+ " | events=" + songEvents.length);
		Conductor.mapBPMChanges(SONG);
        meterChart = system.TimeSignature.hasMeter(SONG.notes);
        automationTimeline = Conductor.tempoMap != null || system.TimeSignature.variableSections(SONG.notes)
            ? new states.editors.charting.ChartTimeline(SONG.bpm, SONG.notes, SONG.tempoAutomation) : null;
        Conductor.changeBPM(SONG.bpm);
        Conductor.syncTempo(0);
        if (chartTestMode) {
            Conductor.songPosition = -Conductor.crochet * 5;
            Conductor.lastSongPos = Conductor.songPosition;
        }

		foreground = new FlxTypedGroup<FlxSprite>();
		foregroundSprites = new FlxTypedGroup<BGSprite>();

		switch (SONG.song.toLowerCase())
		{
			case 'senpai':
				dialogueFile = CoolUtil.coolTextFile(Paths.txt('charts/senpai/senpaiDialogue'));
			case 'roses':
				dialogueFile = CoolUtil.coolTextFile(Paths.txt('charts/roses/rosesDialogue'));
			case 'thorns':
				dialogueFile = CoolUtil.coolTextFile(Paths.txt('charts/thorns/thornsDialogue'));
		}

		#if desktop
		// Making difficulty text for Discord Rich Presence.
		iconRPC = SONG.player2;

		// To avoid having duplicate images in Discord assets
		switch (iconRPC)
		{
			case 'senpai-angry':
				iconRPC = 'senpai';
			case 'monster-christmas':
				iconRPC = 'monster';
			case 'mom-car':
				iconRPC = 'mom';
		}

		// String that contains the mode defined here so it isn't necessary to call changePresence for each mode
		if (isStoryMode)
		{
			detailsText = "Story Mode: Week " + storyWeek;
		}
		else
		{
			detailsText = "Freeplay";
		}

		// String for when the game is paused
		detailsPausedText = "Paused - " + detailsText;
		
		// Updating Discord Rich Presence.
		DiscordClient.changePresence(detailsText, SONG.song + " (" + storyDifficultyText + ")", iconRPC);
		#end

		switch (SONG.song.toLowerCase())
		{
                        case 'spookeez' | 'monster' | 'south': 
                        {
                                curStage = 'spooky';
	                          halloweenLevel = true;

		                  var hallowTex = Paths.getSparrowAtlas('halloween_bg');

	                          halloweenBG = new FlxSprite(-200, -100);
		                  halloweenBG.frames = hallowTex;
	                          halloweenBG.animation.addByPrefix('idle', 'halloweem bg0');
	                          halloweenBG.animation.addByPrefix('lightning', 'halloweem bg lightning strike', 24, false);
	                          halloweenBG.animation.play('idle');
	                          halloweenBG.antialiasing = true;
	                          add(halloweenBG);

		                  isHalloween = true;
		          }
		          case 'pico' | 'blammed' | 'philly': 
                        {
		                  curStage = 'philly';

		                  var bg:FlxSprite = new FlxSprite(-100).loadGraphic(Paths.image('philly/sky'));
		                  bg.scrollFactor.set(0.1, 0.1);
		                  add(bg);

	                          var city:FlxSprite = new FlxSprite(-10).loadGraphic(Paths.image('philly/city'));
		                  city.scrollFactor.set(0.3, 0.3);
		                  city.setGraphicSize(Std.int(city.width * 0.85));
		                  city.updateHitbox();
		                  add(city);

		                  phillyCityLights = new FlxTypedGroup<FlxSprite>();
		                  add(phillyCityLights);

		                  for (i in 0...5)
		                  {
		                          var light:FlxSprite = new FlxSprite(city.x).loadGraphic(Paths.image('philly/win' + i));
		                          light.scrollFactor.set(0.3, 0.3);
		                          light.visible = false;
		                          light.setGraphicSize(Std.int(light.width * 0.85));
		                          light.updateHitbox();
		                          light.antialiasing = true;
		                          phillyCityLights.add(light);
		                  }

		                  var streetBehind:FlxSprite = new FlxSprite(-40, 50).loadGraphic(Paths.image('philly/behindTrain'));
		                  add(streetBehind);

	                          phillyTrain = new FlxSprite(2000, 360).loadGraphic(Paths.image('philly/train'));
		                  add(phillyTrain);

		                  trainSound = new FlxSound().loadEmbedded(Paths.sound('train_passes'));
		                  FlxG.sound.list.add(trainSound);

		                  // var cityLights:FlxSprite = new FlxSprite().loadGraphic(AssetPaths.win0.png);

		                  var street:FlxSprite = new FlxSprite(-40, streetBehind.y).loadGraphic(Paths.image('philly/street'));
	                          add(street);
		          }
		          case 'milf' | 'satin-panties' | 'high':
		          {
		                  curStage = 'limo';
		                  defaultCamZoom = 0.90;

		                  var skyBG:FlxSprite = new FlxSprite(-120, -50).loadGraphic(Paths.image('limo/limoSunset'));
		                  skyBG.scrollFactor.set(0.1, 0.1);
		                  add(skyBG);

		                  var bgLimo:FlxSprite = new FlxSprite(-200, 480);
		                  bgLimo.frames = Paths.getSparrowAtlas('limo/bgLimo');
		                  bgLimo.animation.addByPrefix('drive', "background limo pink", 24);
		                  bgLimo.animation.play('drive');
		                  bgLimo.scrollFactor.set(0.4, 0.4);
		                  add(bgLimo);

		                  grpLimoDancers = new FlxTypedGroup<BackgroundDancer>();
		                  add(grpLimoDancers);

		                  for (i in 0...5)
		                  {
		                          var dancer:BackgroundDancer = new BackgroundDancer((370 * i) + 130, bgLimo.y - 400);
		                          dancer.scrollFactor.set(0.4, 0.4);
		                          grpLimoDancers.add(dancer);
		                  }

		                  var overlayShit:FlxSprite = new FlxSprite(-500, -600).loadGraphic(Paths.image('limo/limoOverlay'));
		                  overlayShit.alpha = 0.5;
		                  // add(overlayShit);

		                  // var shaderBullshit = new BlendModeEffect(new OverlayShader(), FlxColor.RED);

		                  // FlxG.camera.setFilters([new ShaderFilter(cast shaderBullshit.shader)]);

		                  // overlayShit.shader = shaderBullshit;

		                  var limoTex = Paths.getSparrowAtlas('limo/limoDrive');

		                  limo = new FlxSprite(-120, 550);
		                  limo.frames = limoTex;
		                  limo.animation.addByPrefix('drive', "Limo stage", 24);
		                  limo.animation.play('drive');
		                  limo.antialiasing = true;

		                  fastCar = new FlxSprite(-300, 160).loadGraphic(Paths.image('limo/fastCarLol'));
		                  // add(limo);
		          }
		          case 'cocoa' | 'eggnog':
		          {
	                          curStage = 'mall';

		                  defaultCamZoom = 0.80;

		                  var bg:FlxSprite = new FlxSprite(-1000, -500).loadGraphic(Paths.image('christmas/bgWalls'));
		                  bg.antialiasing = true;
		                  bg.scrollFactor.set(0.2, 0.2);
		                  bg.active = false;
		                  bg.setGraphicSize(Std.int(bg.width * 0.8));
		                  bg.updateHitbox();
		                  add(bg);

		                  upperBoppers = new FlxSprite(-240, -90);
		                  upperBoppers.frames = Paths.getSparrowAtlas('christmas/upperBop');
		                  upperBoppers.animation.addByPrefix('bop', "Upper Crowd Bob", 24, false);
		                  upperBoppers.antialiasing = true;
		                  upperBoppers.scrollFactor.set(0.33, 0.33);
		                  upperBoppers.setGraphicSize(Std.int(upperBoppers.width * 0.85));
		                  upperBoppers.updateHitbox();
		                  add(upperBoppers);

		                  var bgEscalator:FlxSprite = new FlxSprite(-1100, -600).loadGraphic(Paths.image('christmas/bgEscalator'));
		                  bgEscalator.antialiasing = true;
		                  bgEscalator.scrollFactor.set(0.3, 0.3);
		                  bgEscalator.active = false;
		                  bgEscalator.setGraphicSize(Std.int(bgEscalator.width * 0.9));
		                  bgEscalator.updateHitbox();
		                  add(bgEscalator);

		                  var tree:FlxSprite = new FlxSprite(370, -250).loadGraphic(Paths.image('christmas/christmasTree'));
		                  tree.antialiasing = true;
		                  tree.scrollFactor.set(0.40, 0.40);
		                  add(tree);

		                  bottomBoppers = new FlxSprite(-300, 140);
		                  bottomBoppers.frames = Paths.getSparrowAtlas('christmas/bottomBop');
		                  bottomBoppers.animation.addByPrefix('bop', 'Bottom Level Boppers', 24, false);
		                  bottomBoppers.antialiasing = true;
	                          bottomBoppers.scrollFactor.set(0.9, 0.9);
	                          bottomBoppers.setGraphicSize(Std.int(bottomBoppers.width * 1));
		                  bottomBoppers.updateHitbox();
		                  add(bottomBoppers);

		                  var fgSnow:FlxSprite = new FlxSprite(-600, 700).loadGraphic(Paths.image('christmas/fgSnow'));
		                  fgSnow.active = false;
		                  fgSnow.antialiasing = true;
		                  add(fgSnow);

		                  santa = new FlxSprite(-840, 150);
		                  santa.frames = Paths.getSparrowAtlas('christmas/santa');
		                  santa.animation.addByPrefix('idle', 'santa idle in fear', 24, false);
		                  santa.antialiasing = true;
		                  add(santa);
		          }
		          case 'winter-horrorland':
		          {
		                  curStage = 'mallEvil';
		                  var bg:FlxSprite = new FlxSprite(-400, -500).loadGraphic(Paths.image('christmas/evilBG'));
		                  bg.antialiasing = true;
		                  bg.scrollFactor.set(0.2, 0.2);
		                  bg.active = false;
		                  bg.setGraphicSize(Std.int(bg.width * 0.8));
		                  bg.updateHitbox();
		                  add(bg);

		                  var evilTree:FlxSprite = new FlxSprite(300, -300).loadGraphic(Paths.image('christmas/evilTree'));
		                  evilTree.antialiasing = true;
		                  evilTree.scrollFactor.set(0.2, 0.2);
		                  add(evilTree);

		                  var evilSnow:FlxSprite = new FlxSprite(-200, 700).loadGraphic(Paths.image("christmas/evilSnow"));
	                          evilSnow.antialiasing = true;
		                  add(evilSnow);
                        }
		          case 'senpai' | 'roses':
		          {
		                  curStage = 'school';

		                  // defaultCamZoom = 0.9;

		                  var bgSky = new FlxSprite().loadGraphic(Paths.image('weeb/weebSky'));
		                  bgSky.scrollFactor.set(0.1, 0.1);
		                  add(bgSky);

		                  var repositionShit = -200;

		                  var bgSchool:FlxSprite = new FlxSprite(repositionShit, 0).loadGraphic(Paths.image('weeb/weebSchool'));
		                  bgSchool.scrollFactor.set(0.6, 0.90);
		                  add(bgSchool);

		                  var bgStreet:FlxSprite = new FlxSprite(repositionShit).loadGraphic(Paths.image('weeb/weebStreet'));
		                  bgStreet.scrollFactor.set(0.95, 0.95);
		                  add(bgStreet);

		                  var fgTrees:FlxSprite = new FlxSprite(repositionShit + 170, 130).loadGraphic(Paths.image('weeb/weebTreesBack'));
		                  fgTrees.scrollFactor.set(0.9, 0.9);
		                  add(fgTrees);

		                  var bgTrees:FlxSprite = new FlxSprite(repositionShit - 380, -800);
		                  var treetex = Paths.getPackerAtlas('weeb/weebTrees');
		                  bgTrees.frames = treetex;
		                  bgTrees.animation.add('treeLoop', [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18], 12);
		                  bgTrees.animation.play('treeLoop');
		                  bgTrees.scrollFactor.set(0.85, 0.85);
		                  add(bgTrees);

		                  var treeLeaves:FlxSprite = new FlxSprite(repositionShit, -40);
		                  treeLeaves.frames = Paths.getSparrowAtlas('weeb/petals');
		                  treeLeaves.animation.addByPrefix('leaves', 'PETALS ALL', 24, true);
		                  treeLeaves.animation.play('leaves');
		                  treeLeaves.scrollFactor.set(0.85, 0.85);
		                  add(treeLeaves);

		                  var widShit = Std.int(bgSky.width * 6);

		                  bgSky.setGraphicSize(widShit);
		                  bgSchool.setGraphicSize(widShit);
		                  bgStreet.setGraphicSize(widShit);
		                  bgTrees.setGraphicSize(Std.int(widShit * 1.4));
		                  fgTrees.setGraphicSize(Std.int(widShit * 0.8));
		                  treeLeaves.setGraphicSize(widShit);

		                  fgTrees.updateHitbox();
		                  bgSky.updateHitbox();
		                  bgSchool.updateHitbox();
		                  bgStreet.updateHitbox();
		                  bgTrees.updateHitbox();
		                  treeLeaves.updateHitbox();

		                  bgGirls = new BackgroundGirls(-100, 190);
		                  bgGirls.scrollFactor.set(0.9, 0.9);

		                  if (SONG.song.toLowerCase() == 'roses')
	                          {
		                          bgGirls.getScared();
		                  }

		                  bgGirls.setGraphicSize(Std.int(bgGirls.width * daPixelZoom));
		                  bgGirls.updateHitbox();
		                  add(bgGirls);
		          }
		          case 'thorns':
		          {
		                  curStage = 'schoolEvil';

		                  var waveEffectBG = new FlxWaveEffect(FlxWaveMode.ALL, 2, -1, 3, 2);
		                  var waveEffectFG = new FlxWaveEffect(FlxWaveMode.ALL, 2, -1, 5, 2);

		                  var posX = 400;
	                          var posY = 200;

		                  var bg:FlxSprite = new FlxSprite(posX, posY);
		                  bg.frames = Paths.getSparrowAtlas('weeb/animatedEvilSchool');
		                  bg.animation.addByPrefix('idle', 'background 2', 24);
		                  bg.animation.play('idle');
		                  bg.scrollFactor.set(0.8, 0.9);
		                  bg.scale.set(6, 6);
		                  add(bg);

		                  /* 
		                           var bg:FlxSprite = new FlxSprite(posX, posY).loadGraphic(Paths.image('weeb/evilSchoolBG'));
		                           bg.scale.set(6, 6);
		                           // bg.setGraphicSize(Std.int(bg.width * 6));
		                           // bg.updateHitbox();
		                           add(bg);

		                           var fg:FlxSprite = new FlxSprite(posX, posY).loadGraphic(Paths.image('weeb/evilSchoolFG'));
		                           fg.scale.set(6, 6);
		                           // fg.setGraphicSize(Std.int(fg.width * 6));
		                           // fg.updateHitbox();
		                           add(fg);

		                           wiggleShit.effectType = WiggleEffectType.DREAMY;
		                           wiggleShit.waveAmplitude = 0.01;
		                           wiggleShit.waveFrequency = 60;
		                           wiggleShit.waveSpeed = 0.8;
		                    */

		                  // bg.shader = wiggleShit.shader;
		                  // fg.shader = wiggleShit.shader;

		                  /* 
		                            var waveSprite = new FlxEffectSprite(bg, [waveEffectBG]);
		                            var waveSpriteFG = new FlxEffectSprite(fg, [waveEffectFG]);

		                            // Using scale since setGraphicSize() doesnt work???
		                            waveSprite.scale.set(6, 6);
		                            waveSpriteFG.scale.set(6, 6);
		                            waveSprite.setPosition(posX, posY);
		                            waveSpriteFG.setPosition(posX, posY);

		                            waveSprite.scrollFactor.set(0.7, 0.8);
		                            waveSpriteFG.scrollFactor.set(0.9, 0.8);

		                            // waveSprite.setGraphicSize(Std.int(waveSprite.width * 6));
		                            // waveSprite.updateHitbox();
		                            // waveSpriteFG.setGraphicSize(Std.int(fg.width * 6));
		                            // waveSpriteFG.updateHitbox();

		                            add(waveSprite);
		                            add(waveSpriteFG);
		                    */
		          }
				  case 'guns' | 'stress' | 'ugh':
				  { 
					defaultCamZoom = 0.90;
					curStage = 'tank';
	
					var bg:BGSprite = new BGSprite('tankSky', -400, -400, 0, 0);
					add(bg);
	
					var tankSky:BGSprite = new BGSprite('tankClouds', FlxG.random.int(-700, -100), FlxG.random.int(-20, 20), 0.1, 0.1);
					tankSky.active = true;
					tankSky.velocity.x = FlxG.random.float(5, 15);
					add(tankSky);
	
					var tankMountains:BGSprite = new BGSprite('tankMountains', -300, -20, 0.2, 0.2);
					tankMountains.setGraphicSize(Std.int(tankMountains.width * 1.2));
					tankMountains.updateHitbox();
					add(tankMountains);
	
					var tankBuildings:BGSprite = new BGSprite('tankBuildings', -200, 0, 0.30, 0.30);
					tankBuildings.setGraphicSize(Std.int(tankBuildings.width * 1.1));
					tankBuildings.updateHitbox();
					add(tankBuildings);
	
					var tankRuins:BGSprite = new BGSprite('tankRuins', -200, 0, 0.35, 0.35);
					tankRuins.setGraphicSize(Std.int(tankRuins.width * 1.1));
					tankRuins.updateHitbox();
					add(tankRuins);
	
					var smokeLeft:BGSprite = new BGSprite('smokeLeft', -200, -100, 0.4, 0.4, ['SmokeBlurLeft'], true);
					add(smokeLeft);
	
					var smokeRight:BGSprite = new BGSprite('smokeRight', 1100, -100, 0.4, 0.4, ['SmokeRight'], true);
					add(smokeRight);
	
					// tankGround.
	
					tankWatchtower = new BGSprite('tankWatchtower', 100, 50, 0.5, 0.5, ['watchtower gradient color']);
					add(tankWatchtower);
	
					tankGround = new BGSprite('tankRolling', 300, 300, 0.5, 0.5, ['BG tank w lighting'], true);
					add(tankGround);
					// tankGround.active = false;
	
					tankmanRun = new FlxTypedGroup<TankmenBG>();
					add(tankmanRun);
	
					var tankGround:BGSprite = new BGSprite('tankGround', -420, -150);
					tankGround.setGraphicSize(Std.int(tankGround.width * 1.15));
					tankGround.updateHitbox();
					add(tankGround);
	
					moveTank();
	
					// smokeLeft.screenCenter();
	
					var fgTank0:BGSprite = new BGSprite('tank0', -500, 650, 1.7, 1.5, ['fg']);
					foregroundSprites.add(fgTank0);
	
					var fgTank1:BGSprite = new BGSprite('tank1', -300, 750, 2, 0.2, ['fg']);
					foregroundSprites.add(fgTank1);
	
					// just called 'foreground' just cuz small inconsistency no bbiggei
					var fgTank2:BGSprite = new BGSprite('tank2', 450, 940, 1.5, 1.5, ['foreground']);
					foregroundSprites.add(fgTank2);
	
					var fgTank4:BGSprite = new BGSprite('tank4', 1300, 900, 1.5, 1.5, ['fg']);
					foregroundSprites.add(fgTank4);
	
					var fgTank5:BGSprite = new BGSprite('tank5', 1620, 700, 1.5, 1.5, ['fg']);
					foregroundSprites.add(fgTank5);
	
					var fgTank3:BGSprite = new BGSprite('tank3', 1300, 1200, 3.5, 2.5, ['fg']);
					foregroundSprites.add(fgTank3);
				  }
				  case 'darnell' | 'lit-up' | '2hot':
					defaultCamZoom = 0.75;
					curStage = 'phillyStreets';

					var scrollingSky = new FlxBackdrop(Paths.image("phillyStreets/phillySkybox", "weekend1"), 0x10);
					scrollingSky.setPosition(-650, -375);
					scrollingSky.scrollFactor.set(0.1, 0.1);
					scrollingSky.scale.set(0.65, 0.65);
					scrollingSky.velocity.x = -22;
					scrollingSky.antialiasing = true;
					add(scrollingSky);

					var phillySkyline = new FlxSprite(-545, -273).loadGraphic(Paths.image("phillyStreets/phillySkyline", "weekend1"));
					phillySkyline.scrollFactor.set(0.2, 0.2);
					phillySkyline.antialiasing = true;
					add(phillySkyline);

					var phillyForegroundCity = new FlxSprite(625, 94).loadGraphic(Paths.image("phillyStreets/phillyForegroundCity", "weekend1"));
					phillyForegroundCity.scrollFactor.set(0.3, 0.3);
					phillyForegroundCity.antialiasing = true;
					add(phillyForegroundCity);
			
					var phillyHighwayLights = new FlxSprite(284-400, 305).loadGraphic(Paths.image("phillyStreets/phillyHighwayLights", "weekend1"));
					phillyHighwayLights.scrollFactor.set(0.7, 1);
					phillyHighwayLights.antialiasing = true;
					add(phillyHighwayLights);
			
					var phillyHighwayLights_lightmap = new FlxSprite(284-400, 305).loadGraphic(Paths.image("phillyStreets/phillyHighwayLights_lightmap", "weekend1"));
					phillyHighwayLights_lightmap.scrollFactor.set(0.7, 1);
					phillyHighwayLights_lightmap.antialiasing = true;
					phillyHighwayLights_lightmap.blend = BlendMode.ADD;
					phillyHighwayLights_lightmap.alpha = 0.6;
					add(phillyHighwayLights_lightmap);
			
					var phillyHighway = new FlxSprite(139-400, 209).loadGraphic(Paths.image("phillyStreets/phillyHighway", "weekend1"));
					phillyHighway.scrollFactor.set(0.7, 1);
					phillyHighway.antialiasing = true;
					add(phillyHighway);
			
					var phillyConstruction = new FlxSprite(1800, 364).loadGraphic(Paths.image("phillyStreets/phillyConstruction", "weekend1"));
					phillyConstruction.scrollFactor.set(0.7, 1);
					phillyConstruction.antialiasing = true;
					add(phillyConstruction);
			
					var phillySmog = new FlxSprite(-6, 245).loadGraphic(Paths.image("phillyStreets/phillySmog", "weekend1"));
					phillySmog.scrollFactor.set(0.8, 1);
					phillySmog.antialiasing = true;
					add(phillySmog);
					
					phillyCarsBack = new FlxSprite(1748, 818);
					phillyCarsBack.frames = Paths.getSparrowAtlas("phillyStreets/phillyCars", "weekend1");
					phillyCarsBack.scrollFactor.set(0.9, 1);
					phillyCarsBack.antialiasing = true;
					phillyCarsBack.flipX = true;
					phillyCarsBack.animation.addByPrefix("car1", "car1", 0, false);
					phillyCarsBack.animation.addByPrefix("car2", "car2", 0, false);
					phillyCarsBack.animation.addByPrefix("car3", "car3", 0, false);
					phillyCarsBack.animation.addByPrefix("car4", "car4", 0, false);
					add(phillyCarsBack);
			
					phillyCars = new FlxSprite(1748, 818);
					phillyCars.frames = Paths.getSparrowAtlas("phillyStreets/phillyCars", "weekend1");
					phillyCars.scrollFactor.set(0.9, 1);
					phillyCars.antialiasing = true;
					phillyCars.animation.addByPrefix("car1", "car1", 0, false);
					phillyCars.animation.addByPrefix("car2", "car2", 0, false);
					phillyCars.animation.addByPrefix("car3", "car3", 0, false);
					phillyCars.animation.addByPrefix("car4", "car4", 0, false);
					add(phillyCars);
					
					phillyTraffic = new FlxSprite(1840, 608);
					phillyTraffic.frames = Paths.getSparrowAtlas("phillyStreets/phillyTraffic", "weekend1");
					phillyTraffic.scrollFactor.set(0.9, 1);
					phillyTraffic.antialiasing = true;
					phillyTraffic.animation.addByPrefix("togreen", "redtogreen", 24, false);
					phillyTraffic.animation.addByPrefix("tored", "greentored", 24, false);
					add(phillyTraffic);
			
					resetCar(true, true);

					var phillyTraffic_lightmap = new FlxSprite(1840, 608).loadGraphic(Paths.image("phillyStreets/phillyTraffic_lightmap", "weekend1"));
					phillyTraffic_lightmap.scrollFactor.set(0.9, 1);
					phillyTraffic_lightmap.antialiasing = true;
					phillyTraffic_lightmap.blend = BlendMode.ADD;
					phillyTraffic_lightmap.alpha = 0.6;
					add(phillyTraffic_lightmap);

					var phillyForeground = new FlxSprite(88, 317).loadGraphic(Paths.image("phillyStreets/phillyForeground", "weekend1"));
					phillyForeground.antialiasing = true;
					add(phillyForeground);

					dimSprite = new FlxSprite().makeGraphic(1, 1, 0xFF000000);
					dimSprite.scale.set(1280/.5, 720/.5);
					dimSprite.updateHitbox();
					dimSprite.screenCenter();
					dimSprite.scrollFactor.set();
					dimSprite.alpha = 0;
					add(dimSprite);
				  case 'blazin':
				    defaultCamZoom = 0.75;
				    curStage = 'phillyBlazin';

                    // Tile coverage is calculated from scaled pixels and the
                    // current camera viewport instead of legacy FlxBackdrop's grid.
                    var skyGraphic = Paths.image("phillyBlazin/skyBlur", "weekend1");
                    var scrollingSky = new TiledSkyBackdrop(skyGraphic, camGame);
                    scrollingSky.setPosition(650, -50);
                    scrollingSky.scrollFactor.set(0.1, 0.1);
                    scrollingSky.scale.set(0.65, 0.65);
                    scrollingSky.updateHitbox();
                    scrollingSky.velocity.x = -22;
                    scrollingSky.antialiasing = true;
                    add(scrollingSky);

                    scrollingSkyAdd = new TiledSkyBackdrop(skyGraphic, camGame, scrollingSky);
                    scrollingSkyAdd.setPosition(scrollingSky.x, scrollingSky.y);
                    scrollingSkyAdd.scrollFactor.set(scrollingSky.scrollFactor.x, scrollingSky.scrollFactor.y);
                    scrollingSkyAdd.scale.set(scrollingSky.scale.x, scrollingSky.scale.y);
                    scrollingSkyAdd.updateHitbox();
                    scrollingSkyAdd.antialiasing = true;
                    scrollingSkyAdd.blend = BlendMode.ADD;
                    scrollingSkyAdd.visible = false;
                    add(scrollingSkyAdd);

		            lightning = new FlxSprite(50, -300);
		            lightning.frames = Paths.getSparrowAtlas("phillyBlazin/lightning", "weekend1");
		            lightning.animation.addByPrefix("strike", "lightning", 24, false);
		            lightning.scrollFactor.set();
		            lightning.scale.set(1.75, 1.75);
		            lightning.visible = false;
		            lightning.updateHitbox();
		            lightning.antialiasing = true;
		            add(lightning);

		            var streetBlur = new FlxSprite(-600 + 152, -175 + 70).loadGraphic(Paths.image("phillyBlazin/streetBlur", "weekend1"));
		            streetBlur.scrollFactor.set(0.2, 0.2);
		            streetBlur.scale.set(1.75, 1.75);
		            streetBlur.updateHitbox();
		            streetBlur.antialiasing = true;
		            add(streetBlur);

		            streetBlurMultiply = new FlxSprite(streetBlur.x, streetBlur.y).loadGraphic(Paths.image("phillyBlazin/streetBlur", "weekend1"));
                        streetBlurMultiply.scrollFactor.set(streetBlur.scrollFactor.x, streetBlur.scrollFactor.y);
                        streetBlurMultiply.scale.set(streetBlur.scale.x, streetBlur.scale.y);
		            streetBlurMultiply.updateHitbox();
		            streetBlurMultiply.antialiasing = true;
		            streetBlurMultiply.blend = BlendMode.MULTIPLY;
		            streetBlurMultiply.visible = false;
		            add(streetBlurMultiply);

		            additionalLighten = new FlxSprite().makeGraphic(1, 1, 0xFFFFFFFF);
		            additionalLighten.scale.set(FlxG.width/defaultCamZoom, FlxG.height/defaultCamZoom);
		            additionalLighten.scrollFactor.set();
		            additionalLighten.updateHitbox();
		            additionalLighten.screenCenter();
		            additionalLighten.visible = false;
		            add(additionalLighten);
		          default:
		          {
		                  defaultCamZoom = 0.9;
		                  curStage = 'stage';
				
		                  stageBg = new FlxSprite(-600, -200).loadGraphic(Paths.image('stageback'));
		                  stageBg.antialiasing = true;
		                  stageBg.scrollFactor.set(0.9, 0.9);
		                  stageBg.active = false;
		                  add(stageBg);

		                  stageFront = new FlxSprite(-650, 600).loadGraphic(Paths.image('stagefront'));
		                  stageFront.setGraphicSize(Std.int(stageFront.width * 1.1));
		                  stageFront.updateHitbox();
		                  stageFront.antialiasing = true;
		                  stageFront.scrollFactor.set(0.9, 0.9);
		                  stageFront.active = false;
		                  add(stageFront);

		                  stageCurtains = new FlxSprite(-500, -300).loadGraphic(Paths.image('stagecurtains'));
		                  stageCurtains.setGraphicSize(Std.int(stageCurtains.width * 0.9));
		                  stageCurtains.updateHitbox();
		                  stageCurtains.antialiasing = true;
		                  stageCurtains.scrollFactor.set(1.3, 1.3);
		                  stageCurtains.active = false;

		                  add(stageCurtains);
		          }
              }

		// Always clear the previous state's script-visible object map.
		Stage.reset();
		var customStageLoaded:Bool = false;
		var customStagePath = system.StageAssets.stagePath(SONG.stage,"json");
		if (system.AssetCatalog.exists(customStagePath,openfl.utils.AssetType.TEXT)) {
			try {
				var customStage = new Stage(system.AssetCatalog.readText(customStagePath));
				customStageLoaded = customStage.valid;
				if (customStageLoaded) {
					defaultCamZoom = Stage.stageZoom;
					if (stageBg != null) stageBg.alpha = 0;
					if (stageFront != null) stageFront.alpha = 0;
					if (stageCurtains != null) stageCurtains.alpha = 0;
				}
			} catch (e:Dynamic) {
				Logger.error("Cannot load custom stage " + customStagePath + ": " + e);
			}
		}

		#if sys
		setScriptFunction();
		#end

		if (curStage.startsWith('school')) {
			introSoundsSuffix = '-pixel';
		}

		if (SONG.gfVersion == null) {
			switch (curStage) {
				case 'limo':
					gfVersion = 'gf-car';
				case 'mall' | 'mallEvil':
					gfVersion = 'gf-christmas';
				case 'school' | 'schoolEvil':
					gfVersion = 'gf-pixel';
				case 'tank':
					gfVersion = 'gf-tankmen';
				case 'phillyStreets' | 'phillyBlazin':
					gfVersion = 'nene';
			}
		} else {
			gfVersion = SONG.gfVersion;
		}

		if (SONG.song.toLowerCase() == 'stress')
			gfVersion = 'pico-speaker';

		abot = new ABot(1100, 740);
		abot.lookLeft();

		if (SONG.song.toLowerCase() == 'blazin')
			abot.setPosition(1100, 1150);

		if (gfVersion == 'nene')
			add(abot);

		gf = new Character(400, 130, gfVersion);
		gf.scrollFactor.set(0.95, 0.95);

		#if sys
		if (customStageLoaded) {
			gf.x = Stage.gfPos[0];
			gf.y = Stage.gfPos[1];
		}
		#end

		gf.x += gf.characterOffset[0];
		gf.y += gf.characterOffset[1];

		switch (gfVersion)
		{
			case 'pico-speaker':
				gf.x -= 50;
				gf.y -= 200;

				var tempTankman:TankmenBG = new TankmenBG(20, 500, true);
				tempTankman.strumTime = 10;
				tempTankman.resetShit(20, 600, true);
				tankmanRun.add(tempTankman);

				for (i in 0...TankmenBG.animationNotes.length)
				{
					if (FlxG.random.bool(16))
					{
						var tankman:TankmenBG = tankmanRun.recycle(TankmenBG);
						// new TankmenBG(500, 200 + FlxG.random.int(50, 100), TankmenBG.animationNotes[i][1] < 2);
						tankman.strumTime = TankmenBG.animationNotes[i][0];
						tankman.resetShit(500, 200 + FlxG.random.int(50, 100), TankmenBG.animationNotes[i][1] < 2);
						tankmanRun.add(tankman);
					}
				}
			case 'nene':
				gf.scrollFactor.set(1, 1);
		}

		dad = new Character(100, 100, SONG.player2);

        #if sys
		if (customStageLoaded) {
			dad.x = Stage.dadPos[0];
			dad.y = Stage.dadPos[1];
		}
		#end

        dad.x += dad.characterOffset[0];
		dad.y += dad.characterOffset[1];

		camPos = new FlxPoint(dad.getGraphicMidpoint().x, dad.getGraphicMidpoint().y);

		switch (SONG.player2)
		{
			case 'gf':
				dad.setPosition(gf.x, gf.y);
				gf.visible = false;
				if (isStoryMode)
				{
					camPos.x += 600;
					tweenCamIn();
				}
			case 'dad':
				camPos.x += 400;
			case 'pico':
				camPos.x += 600;
			case 'senpai':
				camPos.set(dad.getGraphicMidpoint().x + 300, dad.getGraphicMidpoint().y);
			case 'senpai-angry':
				camPos.set(dad.getGraphicMidpoint().x + 300, dad.getGraphicMidpoint().y);
			case 'spirit':
				camPos.set(dad.getGraphicMidpoint().x + 300, dad.getGraphicMidpoint().y);
			case 'darnell':
				camPos.set(dad.getGraphicMidpoint().x + 950, dad.getGraphicMidpoint().y + 400);
		}

		boyfriend = new Boyfriend(770, 100, SONG.player1);

        #if sys
		if (customStageLoaded) {
			boyfriend.x = Stage.bfPos[0];
			boyfriend.y = Stage.bfPos[1];
		}
		#end

		boyfriend.x += boyfriend.characterOffset[0];
		boyfriend.y += boyfriend.characterOffset[1];

		// REPOSITIONING PER STAGE
		switch (curStage)
		{
			case 'limo':
				boyfriend.y -= 220;
				boyfriend.x += 260;

				resetFastCar();
				add(fastCar);

			case 'mall':
				boyfriend.x += 200;

			case 'mallEvil':
				boyfriend.x += 320;
				dad.y -= 80;
			case 'school':
				boyfriend.x += 200;
				boyfriend.y += 220;
				gf.x += 180;
				gf.y += 300;
			case 'schoolEvil':
				// trailArea.scrollFactor.set();

				var evilTrail = new FlxTrail(dad, null, 4, 24, 0.3, 0.069);
				// evilTrail.changeValuesEnabled(false, false, false, false);
				// evilTrail.changeGraphic()
				add(evilTrail);
				// evilTrail.scrollFactor.set(1.1, 1.1);

				boyfriend.x += 200;
				boyfriend.y += 220;
				gf.x += 180;
				gf.y += 300;
			case "tank":
				gf.y += 10;
				gf.x -= 30;
				boyfriend.x += 40;
				boyfriend.y += 0;
				dad.y += 60;
				dad.x -= 80;

				if (gfVersion != 'pico-speaker')
				{
					gf.x -= 170;
					gf.y -= 75;
				}
			case "phillyStreets":
				boyfriend.x = 2151 - 271;
				boyfriend.y = 1228 - 450;

                dad.x = 900 - 275;
				dad.y = 1110 - 475;

				gf.x = 1453 - 203;
				gf.y = 430;
			case "phillyBlazin":
                boyfriend.setPosition(900 + boyfriend.characterOffset[0], 800 + boyfriend.characterOffset[1]);
                gf.setPosition(1453 - 453 + gf.characterOffset[0], 610 + gf.characterOffset[1]);
                dad.setPosition(300 + dad.characterOffset[0], 800 + dad.characterOffset[1]);

                // Initial camera position uses the opponent's authored camera offset.
                camPos.set(dad.getGraphicMidpoint().x + 150 + 50 - 150,
                    dad.getGraphicMidpoint().y - 100 - 455 + 100);
		}

		// JSON positions are authoritative even when a chart reuses a stock song name.
		if (customStageLoaded) {
			gf.setPosition(Stage.gfPos[0] + gf.characterOffset[0], Stage.gfPos[1] + gf.characterOffset[1]);
			dad.setPosition(Stage.dadPos[0] + dad.characterOffset[0], Stage.dadPos[1] + dad.characterOffset[1]);
			boyfriend.setPosition(Stage.bfPos[0] + boyfriend.characterOffset[0], Stage.bfPos[1] + boyfriend.characterOffset[1]);
			if (SONG.player2 == "gf") dad.setPosition(gf.x,gf.y);
		}

        // Explicit camera routing also covers multi-part Adobe sprites.
        boyfriend.cameras = [camGame];
        dad.cameras = [camGame];
        gf.cameras = [camGame];
        if (abot != null) abot.cameras = [camGame];

		gfGroup = new FlxTypedGroup<Character>();
		boyfriendGroup = new FlxTypedGroup<Boyfriend>();
		dadGroup = new FlxTypedGroup<Character>();

		// Reuse the initial characters too when a script later switches back.
		boyfriendMap.set(boyfriend.curCharacter, boyfriend);
		dadMap.set(dad.curCharacter, dad);
		gfMap.set(gf.curCharacter, gf);

		add(gfGroup);
		gfGroup.add(gf);

		// Shitty layering but whatev it works LOL
		if (curStage == 'limo')
			add(limo);

		if (dadIsBetter == false) {
			if (SONG.song.toLowerCase() != 'tutorial') {
				add(boyfriendGroup);
				boyfriendGroup.add(boyfriend);
			}
		}

        if (dadIsBetter == true) {
			add(dadGroup);
			dadGroup.add(dad);
		}

        #if sys
		if (dadIsBetter == false) {
			callOnScripts("betweenCharacters", []);
		}
		#end

        if (curStage == "phillyStreets") {
			characterGlow = new FlxSprite();
			characterGlow.visible = false;
			add(characterGlow);
		}

        if (dadIsBetter == false) {
		    add(dadGroup);
		    dadGroup.add(dad);
		}

        #if sys
		if (dadIsBetter == true) {
			callOnScripts("betweenCharacters", []);
		}
		#end

		if (dadIsBetter == true) {
			if (SONG.song.toLowerCase() != 'tutorial') {
				add(boyfriendGroup);
				boyfriendGroup.add(boyfriend);
			}
		}

		if (SONG.song.toLowerCase() == 'tutorial') {
			add(boyfriendGroup);
			boyfriendGroup.add(boyfriend);
		}

        if (curStage == "phillyStreets") {
			var spraycanPile = new FlxSprite(920, 1045).loadGraphic(Paths.image("phillyStreets/SpraycanPile", "weekend1"));
		    spraycanPile.antialiasing = true;
		    add(spraycanPile);

			kickedCan = new AtlasSprite(spraycanPile.x - 430, spraycanPile.y - 840, Paths.getTextureAtlas("spraycanAtlas", "weekend1"));
			kickedCan.antialiasing = true;
			kickedCan.visible = false;
			kickedCan.addAnimationByLabel("start", "Can Start", 24, false);
			kickedCan.addAnimationByFrame("kickUp", 0, 8, 24, false);
			kickedCan.addAnimationByFrame("kickUpSlow", 0, 8, 17, false);
			kickedCan.addAnimationByFrame("kickForward", 8, 11, 24, false);
			kickedCan.addAnimationByLabel("hit", "Hit Pico", 24, false);
			kickedCan.addAnimationByLabel("shot", "Can Shot", 24, false);
			kickedCan.animationEndCallback = function(name) {
				if(name == "hit" || name == "shot"){
					kickedCan.visible = false;
				}
			}
			add(kickedCan);
		}

        if (curStage == "phillyBlazin") {
			boyfriend.color = 0xFFDEDEDE;
		    dad.color = 0xFFDEDEDE;

            // The stock arena places the spectator in the same world space
            // as its stage objects. Custom stages keep their own parallax.
            gf.scrollFactor.set(0.7, 0.7);
		    gf.color = 0xFF888888;
            if (abot != null && gfVersion == "nene") abot.lightingSource = gf;
		}

        if (curStage == "phillyStreets" || curStage == "phillyBlazin") {
			var rainStrength = (curStage == "phillyBlazin") ? 0.5 : (curStage == "phillyStreets") ? 0 : 0;
            rainShader = new shaders.RainShader(rainStrength, FlxG.height / 200);

			var shaderFilter = new ShaderFilter(rainShader.shader);
			camGame.setFilters([shaderFilter]);
			camGame.filtersEnabled = true;
			add(rainShader);

            if (curStage == "phillyBlazin") {
                rainShader.uIntensity = rainStrength;
                rainInensityEnd = rainStrength;
            } else if (SONG.song.toLowerCase() == 'darnell') {
				rainShader.uIntensity = 0;
				rainInensityEnd = 0.1;
			} else if (SONG.song.toLowerCase() == '2hot') {
				rainShader.uIntensity = 0.2;
				rainInensityEnd = 0.3;
			} else {
				rainShader.uIntensity = 0.1;
				rainInensityEnd = 0.2;
			}
		}

		add(foreground);
		add(foregroundSprites);

		var doof:DialogueBox = new DialogueBox(false, dialogueFile);
		// doof.x += 70;
		// doof.y = FlxG.height * 0.5;
		doof.scrollFactor.set();
		doof.finishThing = startCountdown;

        if (chartTestMode)
            Conductor.songPosition = -Conductor.crochet * 5;
        else
            Conductor.songPosition = -5000 / Conductor.songPosition;

		strumLine = new FlxSprite(0, 50).makeGraphic(FlxG.width, 10);
		if (Config.downScroll)
			strumLine.y = FlxG.height - 150;
		strumLine.scrollFactor.set();

		strumLineNotes = new FlxTypedGroup<FlxSprite>();
		add(strumLineNotes);

		playerStrums = new FlxTypedGroup<FlxSprite>();
        dadStrums = new FlxTypedGroup<FlxSprite>();

		// startCountdown();

		generateSong(SONG.song);

		// add(strumLine);

		camFollow = new FlxPoint();
		camFollowPos = new FlxObject(0, 0, 1, 1);

		snapCamFollowToPos(camPos.x, camPos.y);
		if (prevCamFollow != null)
		{
			camFollow = prevCamFollow;
			prevCamFollow = null;
		}
		if (prevCamFollowPos != null)
		{
			camFollowPos = prevCamFollowPos;
			prevCamFollowPos = null;
		}
		add(camFollowPos);

		FlxG.camera.follow(camFollowPos, LOCKON, 1);
		// FlxG.camera.setScrollBounds(0, FlxG.width, 0, FlxG.height);
		FlxG.camera.zoom = defaultCamZoom;
		FlxG.camera.focusOn(camFollow);
        rememberCameraPosition();

		FlxG.worldBounds.set(0, 0, FlxG.width, FlxG.height);

		FlxG.fixedTimestep = false;

		healthBarBG = new FlxSprite(0, FlxG.height * 0.9).loadGraphic(Paths.image('healthBar'));
		if (Config.downScroll)
			healthBarBG.y = 80;
		healthBarBG.screenCenter(X);
		healthBarBG.scrollFactor.set();
		add(healthBarBG);

		healthBar = new FlxBar(healthBarBG.x + 4, healthBarBG.y + 4, RIGHT_TO_LEFT, Std.int(healthBarBG.width - 8), Std.int(healthBarBG.height - 8), this,
			'health', 0, 2);
		healthBar.scrollFactor.set();
		healthBar.createFilledBar(0xFFFF0000, 0xFF66FF33);
		// healthBar
		add(healthBar);

		iconP1 = new HealthIcon(boyfriend.healthIcon, true);
		iconP1.y = healthBar.y - (iconP1.height / 2);
		add(iconP1);

		iconP2 = new HealthIcon(dad.healthIcon, false);
		iconP2.y = healthBar.y - (iconP2.height / 2);
		add(iconP2);

        // A newly constructed FlxBar has not yet read its bound health field.
        // Set the value and position both icons before the first rendered frame.
        syncHealthHud(true);

		scoreTxt = new FlxText(0, healthBarBG.y + 30, FlxG.width, "", 20);
		scoreTxt.setFormat(Paths.font("vcr.ttf"), 20, FlxColor.WHITE, CENTER, OUTLINE, 0xFF000000);
		scoreTxt.borderSize = 2;
		scoreTxt.scrollFactor.set();
		add(scoreTxt);

		botplayTxt = new FlxText(0, 0, FlxG.width, "> BOTPLAY <", 28);
		botplayTxt.setFormat(Paths.font("vcr.ttf"), 28, FlxColor.WHITE, CENTER, OUTLINE, 0xFF000000);
		botplayTxt.scrollFactor.set();
		botplayTxt.borderSize = 2;
		botplayTxt.y = 90;
		if (middleScrollEnabled())
			botplayTxt.y = 15;
		if (Config.downScroll)
			botplayTxt.y = FlxG.height - 105;
		if (middleScrollEnabled()) {
			if (Config.downScroll)
			    botplayTxt.y = FlxG.height - 40;
		}
		add(botplayTxt);

		strumLineNotes.cameras = [camHUD];
		notes.cameras = [camHUD];
		healthBar.cameras = [camHUD];
		healthBarBG.cameras = [camHUD];
		iconP1.cameras = [camHUD];
		iconP2.cameras = [camHUD];
		scoreTxt.cameras = [camHUD];
		botplayTxt.cameras = [camHUD];
		doof.cameras = [camOther];

		// if (SONG.song == 'South')
		// FlxG.camera.alpha = 0.7;
		// UI_camera.zoom = 1;

		// cameras = [FlxG.cameras.list[1]];
		startingSong = true;

		if (storyCutscenesEnabled() && !seenCutscene)
		{
			switch (curSong.toLowerCase())
			{
				case "monster":
					var whiteScreen:FlxSprite = new FlxSprite(0, 0).makeGraphic(Std.int(FlxG.width * 2), Std.int(FlxG.height * 2), FlxColor.WHITE);
					add(whiteScreen);
					whiteScreen.scrollFactor.set();
					whiteScreen.blend = ADD;
					camHUD.visible = false;
					snapCamFollowToPos(dad.getMidpoint().x + 150, dad.getMidpoint().y - 100);
					inCutscene = true;

					FlxTween.tween(whiteScreen, {alpha: 0}, 1, {
						startDelay: 0.1,
						ease: FlxEase.linear,
						onComplete: function(twn:FlxTween)
						{
							camHUD.visible = true;
							remove(whiteScreen);
							startCountdown();
						}
					});

					FlxG.sound.play(Paths.soundRandom('thunder_', 1, 2));
					if(gf != null) gf.playAnim('scared', true);
					boyfriend.playAnim('scared', true);
				case "winter-horrorland":
					var blackScreen:FlxSprite = new FlxSprite(0, 0).makeGraphic(Std.int(FlxG.width * 2), Std.int(FlxG.height * 2), FlxColor.BLACK);
					add(blackScreen);
					blackScreen.scrollFactor.set();
					camHUD.visible = false;
					inCutscene = true;

					new FlxTimer().start(0.1, function(tmr:FlxTimer)
					{
						remove(blackScreen);
						FlxG.sound.play(Paths.sound('Lights_Turn_On'));
						snapCamFollowToPos(400, -2050);
						FlxG.camera.focusOn(camFollow);
						FlxG.camera.zoom = 1.5;

						new FlxTimer().start(0.8, function(tmr:FlxTimer)
						{
							camHUD.visible = true;
							remove(blackScreen);
							FlxTween.tween(FlxG.camera, {zoom: defaultCamZoom}, 2.5, {
								ease: FlxEase.quadInOut,
								onComplete: function(twn:FlxTween)
								{
									startCountdown();
								}
							});
						});
					});
				case 'senpai':
					schoolIntro(doof);
				case 'roses':
					FlxG.sound.play(Paths.sound('ANGRY'));
					schoolIntro(doof);
				case 'thorns':
					schoolIntro(doof);
				case 'ugh':
					startVideo('ughCutscene');
				case 'guns':
					startVideo('gunsCutscene');
				case 'stress':
					startVideo('stressCutscene');
				case 'darnell':
					darnellVideo();
                default:
                    #if sys
                    var cutscenePath = system.AssetCatalog.dataPath("cutscenes/" + SONG.song.toLowerCase() + ".hx");
                    if (cutscenePath == null) cutscenePath = system.python.PythonPaths.find("cutscenes/" + SONG.song.toLowerCase() + ".py");
                    var previousScriptCount = scripts.length;
                    if (cutscenePath != null) addScript(cutscenePath);
                    if (scripts.length > previousScriptCount) {
                        var cutsceneScript = scripts[scripts.length - 1];
                        if (cutsceneScript.hasFunction("startCutscene")) {
                            inCutscene = true;
                            setOnScripts("inCutscene", true);
                            var result = cutsceneScript.callFunction("startCutscene", []);
                            if ((!cutsceneScript.lastCallOK || result == false) && !runVideo)
                                startCountdown();
                            // A successful asynchronous hook owns the countdown.
                        } else startCountdown();
                    } else startCountdown();
                    #else
                    startCountdown();
                    #end
			}
			seenCutscene = true;
		}
		else
		{
			switch (curSong.toLowerCase())
			{
				default:
					startCountdown();
			}
		}

		super.create();

		#if sys
		callOnScripts("createPost", []);
		#end
        Logger.success("PlayState ready: " + SONG.song + " | stage=" + curStage + " | player=" + SONG.player1 + " | opponent=" + SONG.player2);
        if (chartTestMode && chartSeekStart >= 0) {
            // createPost may have changed health or replaced the icons.
            syncHealthHud(true);
            Logger.log("Chart seek: PlayState created; waiting for transition");
        }
	}

	#if sys
    function addScript(path:String) {
		if (!system.AssetCatalog.exists(path,openfl.utils.AssetType.TEXT)) return;

        var newScript:ModScripts = new ModScripts("gameplay");
        newScript.pythonOwner = this;
        if (system.python.PythonPaths.isPython(path)) {
            if (newScript.loadScript(path)) scripts.push(newScript);
            return;
        }
        var variables = newScript.interp.variables;

		variables.set("add", function(value:FlxObject) {
			add(value);
		});

		variables.set("remove", function(value:FlxObject) {
			remove(value);
		});

		variables.set("insert", function(position:Int, value:FlxObject) {
			insert(position, value);
		});

		variables.set("removeStage", function() {
            if (stageBg != null) remove(stageBg);
            if (stageFront != null) remove(stageFront);
            if (stageCurtains != null) remove(stageCurtains);
		});

        variables.set("startVideo", function(videoFile:String, ?library:String):Bool {
            // Preserve seek replay's old no-op behavior.
            if (isChartSeeking) return true;
            return startVideo(videoFile, library);
        });
        variables.set("skipVideo", function():Bool {
            return skipVideo();
        });

		variables.set("getObject", function(object:String) {
			var object:FlxSprite = Stage.objectMap.get(object);
			return object;
		});

        // Register named functions in create/createPost. Execute them through
        // the owning interpreter, retaining normal script errors/log context.
        variables.set("registerNoteBehavior", function(type:String, phase:String, callbackName:String):Bool {
            if (scripts.indexOf(newScript) < 0 || callbackName == null
                || !Reflect.isFunction(variables.get(callbackName))) {
                Logger.warn("Invalid note behavior callback: " + callbackName + " (register in create/createPost)");
                return false;
            }
            return noteBehaviors.register(type, phase, function(note:Note):Bool {
                return newScript.callFunction(callbackName, [note]) == true;
            });
        });

		variables.set("members", members);

		variables.set("camFollow", camFollow);
		variables.set("camFollowPos", camFollowPos);

		variables.set("boyfriend", boyfriend);
		variables.set("dad", dad);
		variables.set("gf", gf);

		variables.set("boyfriendGroup", boyfriendGroup);
		variables.set("dadGroup", dadGroup);
		variables.set("gfGroup", gfGroup);

		variables.set("camHUD", camHUD);
		variables.set("camGame", camGame);
		variables.set("camOther", camOther);

		variables.set("defaultCamZoom", defaultCamZoom);
		variables.set("curSong", SONG.song);
		variables.set("SONG", SONG);
		variables.set("curStage", curStage);

		variables.set("this", this);
        variables.set("changeNoteSkin", function(id:String):Bool return changeNoteSkin(id));
        variables.set("setModifier", setModifier);
        variables.set("tweenModifier", tweenModifier);
        variables.set("getModifier", getModifier);
        variables.set("clearModifiers", clearModifiers);

		variables.set("inCutscene", inCutscene);
		variables.set("curBeat", curBeat);
		variables.set("curStep", curStep);
        variables.set("isChartSeeking", isChartSeeking);
        variables.set("chartSeekTarget", chartSeekTarget);

		variables.set("playerStrums", playerStrums);
		variables.set("dadStrums", dadStrums);
		variables.set("strumLineNotes", strumLineNotes);

		variables.set("noteSplashes", bigSplashy);

		if (SONG.notes[sectionForStep()] != null){
			variables.set('mustHitSection', SONG.notes[sectionForStep()].mustHitSection);
			variables.set('altAnim', SONG.notes[sectionForStep()].altAnim);
            var meter = system.TimeSignature.of(SONG.notes[sectionForStep()]);
            variables.set("timeSignatureNumerator", meter.numerator);
            variables.set("timeSignatureDenominator", meter.denominator);
            variables.set("beatInBar", 0);
            variables.set("barInSection", 0);
		}

        // A broken top-level script is logged by its interpreter; don't
        // continue calling partially installed gameplay hooks.
        var disk=system.AssetCatalog.diskPath(path);
        if (disk!=null) {
            if (newScript.loadScript(disk)) scripts.push(newScript);
        } else {
            try {
                if (newScript.runSource(system.AssetCatalog.readText(path),path)) scripts.push(newScript);
            } catch (e:Dynamic) {Logger.error("Cannot read script "+path+": "+e);}
        }
	}

    function setScriptFunction() {
        scripts = [];

        var chartScript = ModPaths.script("data/charts/" + SONG.song.toLowerCase() + "/script");
        addScript(chartScript);
        if (chartScript == null)
            addScript(system.AssetCatalog.basePath("data/charts/" + SONG.song.toLowerCase() + "/script.hx",null,openfl.utils.AssetType.TEXT));
        for (name in ["script","modchart"]) {
            addScript(system.python.PythonPaths.find("charts/" + SONG.song.toLowerCase() + "/" + name + ".py"));
            addScript(system.python.PythonPaths.find("songs/" + SONG.song.toLowerCase() + "/" + name + ".py"));
        }
        for (path in system.python.PythonPaths.globalScripts()) addScript(path);
        for (path in system.python.PythonPaths.hookPaths("states/PlayState.py")) addScript(path);

        for (modFolder in ModPaths.getModFolders()) {
            if (modFolder.enabled) {
				var modScriptFolderPath:String = ModPaths.modPath(modFolder.folder, 'data/scripts');
				if (ModPaths.isDirectory(modScriptFolderPath)) {
					for (file in ModPaths.readDirectory(modScriptFolderPath)) {
                        if (file != null && file.endsWith('.hx')) {
							addScript(ModPaths.modPath(modFolder.folder, 'data/scripts/' + file));
                        }
                    }
                }
            }
        }

        var stageScript = system.StageAssets.stagePath(SONG.stage,"hx");
        addScript(stageScript);
        addScript(system.python.PythonPaths.find("stages/" + SONG.stage + ".py"));

        callOnScripts('create', []);
    }

    public function setOnScripts(varName:String, value:Dynamic) {
        for (s in scripts) {
            if (s != null && s.interp != null) {
                s.setScriptValue(varName, value);
            }
        }
    }

    private function publishScriptTiming(sectionIndex:Int):Void {
        setOnScripts("curStep", curStep);
        setOnScripts("curBeat", curBeat);
        setOnScripts("curSection", sectionIndex);
        if (sectionIndex >= 0 && sectionIndex < SONG.notes.length && SONG.notes[sectionIndex] != null) {
            setOnScripts("mustHitSection", SONG.notes[sectionIndex].mustHitSection);
            setOnScripts("altAnim", SONG.notes[sectionIndex].altAnim);
            var meter = system.TimeSignature.of(SONG.notes[sectionIndex]);
            setOnScripts("timeSignatureNumerator", meter.numerator);
            setOnScripts("timeSignatureDenominator", meter.denominator);
            var start = automationTimeline == null ? sectionIndex * 16 : automationTimeline.steps[sectionIndex];
            var local = Std.int(Math.max(0, curStep - start));
            setOnScripts("beatInBar", Std.int(local / system.TimeSignature.beatSteps(meter)) % meter.numerator);
            setOnScripts("barInSection", Std.int(local / system.TimeSignature.barSteps(meter)));
        }
    }

    public function callOnScripts(funcName:String, args:Array<Dynamic>) {
        for (s in scripts) {
            if (s != null) {
                s.callFunction(funcName, args);
            }
        }
    }
    #end

	function schoolIntro(?dialogueBox:DialogueBox):Void
	{
		camHUD.visible = false;

		var black:FlxSprite = new FlxSprite(-100, -100).makeGraphic(FlxG.width * 2, FlxG.height * 2, FlxColor.BLACK);
		black.scrollFactor.set();
		add(black);

		var red:FlxSprite = new FlxSprite(-100, -100).makeGraphic(FlxG.width * 2, FlxG.height * 2, 0xFFff1b31);
		red.scrollFactor.set();

		var senpaiEvil:FlxSprite = new FlxSprite();
		senpaiEvil.frames = Paths.getSparrowAtlas('weeb/senpaiCrazy');
		senpaiEvil.animation.addByPrefix('idle', 'Senpai Pre Explosion', 24, false);
		senpaiEvil.setGraphicSize(Std.int(senpaiEvil.width * 6));
		senpaiEvil.scrollFactor.set();
		senpaiEvil.updateHitbox();
		senpaiEvil.screenCenter();

		if (SONG.song.toLowerCase() == 'roses' || SONG.song.toLowerCase() == 'thorns')
		{
			remove(black);

			if (SONG.song.toLowerCase() == 'thorns')
			{
				add(red);
			}
		}

		new FlxTimer().start(0.3, function(tmr:FlxTimer)
		{
			black.alpha -= 0.15;

			if (black.alpha > 0)
			{
				tmr.reset(0.3);
			}
			else
			{
				if (dialogueBox != null)
				{
					inCutscene = true;

					if (SONG.song.toLowerCase() == 'thorns')
					{
						add(senpaiEvil);
						senpaiEvil.alpha = 0;
						new FlxTimer().start(0.3, function(swagTimer:FlxTimer)
						{
							senpaiEvil.alpha += 0.15;
							if (senpaiEvil.alpha < 1)
							{
								swagTimer.reset();
							}
							else
							{
								senpaiEvil.animation.play('idle');
								FlxG.sound.play(Paths.sound('Senpai_Dies'), 1, false, null, true, function()
								{
									remove(senpaiEvil);
									remove(red);
									FlxG.camera.fade(FlxColor.WHITE, 0.01, true, function()
									{
										add(dialogueBox);
									}, true);
								});
								new FlxTimer().start(3.2, function(deadTime:FlxTimer)
								{
									FlxG.camera.fade(FlxColor.WHITE, 1.6, false);
								});
							}
						});
					}
					else
						add(dialogueBox);
				}
				else
					startCountdown();

				remove(black);
			}
		});
	}

    public var runVideo:Bool = false;
    public var videoOver:Bool = false;
    #if VIDEOS
    public var video:FlxVideo = null;
    #else
    public var video:Dynamic = null;
    #end
    public var black:FlxSprite = null;
    /** Disable automatic outro videos from a mod without replacing endSong. */
    public var playEndVideo:Bool = true;
    var videoSession:CutsceneSession;
    var videoLibrary:String;
    var videoLaunched:Bool = false;
    var videoPlaying:Bool = false;
    var videoStartWait:Float = 0;
    var videoHUDVisible:Bool = true;
    var destroyingPlayState:Bool = false;
    var songCompletionDispatched:Bool = false;

    function darnellVideo():Void {
        inCutscene = true;
        camHUD.visible = false;
        FlxG.camera.zoom = 1.3;
        requestVideo("darnellCutscene", darnellIntro);
    }

    function darnellIntro() {
        inCutscene = true;
        camHUD.visible = false;
        #if sys
        setOnScripts("inCutscene", true);
        #end
	    var beatTime:Float;
	    var picoPos:FlxPoint;
	    var darnellPos:FlxPoint;
	    var cutsceneManager:CutsceneManager;

		picoPos = new FlxPoint(boyfriend.getMidpoint().x - 100 + boyfriend.cameraOffset[0], boyfriend.getMidpoint().y - 100 + boyfriend.cameraOffset[1]);
		darnellPos = new FlxPoint(dad.getMidpoint().x + 150 + dad.cameraOffset[0], dad.getMidpoint().y - 100 + dad.cameraOffset[1]);

		beatTime = Conductor.getBeatTimeFromBpm(168);

		FlxG.sound.play(Paths.music("darnellCanCutscene", "weekend1"));
		camGame.fade(0xFF000000, 2, true);

		boyfriend.playAnim("pissed", true);
		dad.playAnim("idleLoop", true);
		gf.playAnim("idleLoop", true);

		boyfriend.playAnim("pissed", true, false, 24);

        camFollowPos.setPosition(picoPos.x + 250, picoPos.y);
	    FlxTween.tween(FlxG.camera, {zoom: 1.3}, 2, { ease: FlxEase.quadInOut });

		cutsceneManager = new CutsceneManager();
		add(cutsceneManager);

		cutsceneManager.addEvent(2, function() {
			FlxTween.tween(camFollowPos, {x: darnellPos.x + 180, y: darnellPos.y}, 2.5, { ease: FlxEase.quadInOut });
			FlxTween.tween(FlxG.camera, {zoom: 0.68}, 2.5, { ease: FlxEase.quadInOut });
		});

		cutsceneManager.addEvent(beatTime * 12, function() {
			dad.playAnim('lightCan', true);
			FlxG.sound.play(Paths.sound("Darnell_Lighter", "weekend1"));
		});

		cutsceneManager.addEvent(beatTime * 15, function() {
			boyfriend.playAnim('reload-cutscene', true);
			FlxG.sound.play(Paths.sound("Gun_Prep", "weekend1"));
			createBullet();
		});

		cutsceneManager.addEvent(beatTime * 16, function() {
			dad.playAnim('kickCan', true);
			FlxG.sound.play(Paths.sound("Kick_Can_UP", "weekend1"));
			canKickSlow();
		});

		cutsceneManager.addEvent(beatTime * 17.5, function() {
			dad.playAnim('kneeCan', true);
			FlxG.sound.play(Paths.sound("Kick_Can_FORWARD", "weekend1"));
			canKickForward();
		});

		cutsceneManager.addEvent(beatTime * 18, function() {
			boyfriend.playAnim('shoot-cutscene', true);
			FlxG.sound.play(Paths.sound("shot" + FlxG.random.int(1, 4), "weekend1"));
			FlxTween.tween(camFollowPos, {x: darnellPos.x + 100, y: darnellPos.y}, 1, { ease: FlxEase.quadInOut });
			stageDarken();
			canShot();
		});

		cutsceneManager.addEvent(beatTime * 19, function() {
			dad.playAnim('idle', true);
		});

		cutsceneManager.addEvent(beatTime * 20, function() {
			dad.playAnim('laughCutscene', true);
			FlxG.sound.play(Paths.sound("cutscene/darnell_laugh", "weekend1"));
		});

		cutsceneManager.addEvent(beatTime * 20.5, function() {
			gf.playAnim('laughCutscene', true);
			FlxG.sound.play(Paths.sound("cutscene/nene_laugh", "weekend1"));
		});

		cutsceneManager.addEvent(9, function() {
			camHUD.visible = true;
			startCountdown();

			FlxTween.tween(camFollowPos, {x: darnellPos.x, y: darnellPos.y}, 2, { ease: FlxEase.sineInOut });
			FlxTween.tween(FlxG.camera, {zoom: 0.75}, 2, { ease: FlxEase.sineInOut });
		});

        cutsceneManager.onComplete.add(function() {
            if (!countdownPrepared && !startedCountdown) startCountdown();
        });
        cutsceneManager.start();
    }

    /** Cutscenes belong to a real Story Mode playthrough, never Freeplay
        or a chart-editor attempt (even after disabling chart test mode). */
    inline function storyCutscenesEnabled():Bool
        return isStoryMode && !startedInChartEditor && !isChartSeeking && !destroyingPlayState;

    /** Request a local intro/outro MP4. True means the continuation is owned
        by this request, including the fallback if the video is unavailable. */
    public function startVideo(name:String, ?library:String):Bool {
        if (!storyCutscenesEnabled()) return false;
        if (!endingSong && (startedCountdown || countdownPrepared)) {
            Logger.warn("Video cutscene ignored during gameplay: " + name);
            return false;
        }
        if (songCompletionDispatched) return false;
        return requestVideo(name, startAndEnd, library);
    }

    function requestVideo(name:String, continuation:Void->Void, ?library:String):Bool {
        cinematicOverlay.remove();
        if (!storyCutscenesEnabled() || videoSession != null) return false;
        videoSession = new CutsceneSession(name, continuation);
        videoLibrary = library;
        videoLaunched = false;
        videoPlaying = false;
        videoStartWait = 0;
        videoHUDVisible = camHUD.visible;
        runVideo = true;
        videoOver = false;
        inCutscene = true;
        camHUD.visible = false;
        #if sys
        setOnScripts("inCutscene", true);
        #end
        black = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
        black.scrollFactor.set(0, 0);
        black.cameras = [camOther];
        add(black);
        Logger.info("Video cutscene queued: " + name + (endingSong ? " (outro)" : " (intro)"));
        return true;
    }

    public function skipVideo():Bool {
        return videoSession != null && videoSession.requestFinish("skipped");
    }

    function launchVideoCutscene(session:CutsceneSession):Void {
        videoLaunched = true;
        #if VIDEOS
        try {
            var filepath = Paths.resolveVideo(session.name, videoLibrary);
            if (filepath == null) {
                session.requestFinish("missing file");
                return;
            }
            var player = new FlxVideo();
            video = player;
            // Register before load/play, and only let this session's callbacks
            // submit a result. Disposal and continuation run in update, not VLC.
            player.onEndReached.add(function() {
                if (videoSession == session) session.requestFinish("completed");
            }, true);
            player.onPlaying.add(function() {
                if (videoSession == session) videoPlaying = true;
            }, true);
            // Different hxvlc releases use different error-signal payloads.
            // An optional Dynamic parameter accepts both interfaces.
            try {
                var errorSignal:Dynamic = Reflect.getProperty(player, "onEncounteredError");
                if (errorSignal != null) errorSignal.add(function(?message:Dynamic) {
                    if (videoSession == session) session.requestFinish("decoder error" + (message == null ? "" : ": " + Std.string(message)));
                }, true);
            } catch (error:Dynamic) {
                Logger.debug("Video error signal unavailable: " + error);
            }
            if (!player.load(filepath)) {
                session.requestFinish("load failed");
                return;
            }
            // Older hxvlc versions may already add this display object.
            if (player.parent == null) FlxG.game.addChild(player);
            player.play();
            Logger.info("Video cutscene opened: " + filepath);
        } catch (error:Dynamic) {
            session.requestFinish("playback error: " + Std.string(error));
        }
        #else
        session.requestFinish("VIDEOS disabled");
        #end
    }

    function updateVideoCutscene(elapsed:Float):Void {
        var session = videoSession;
        if (session == null) return;
        if (FlxG.keys.justPressed.ENTER || FlxG.keys.justPressed.ESCAPE) skipVideo();
        if (session.reason == null) {
            // Don't start audio under the incoming state transition.
            if (!videoLaunched && !system.StateTransition.isBusy()) launchVideoCutscene(session);
            else if (videoLaunched && !videoPlaying) {
                videoStartWait += elapsed;
                if (videoStartWait >= 10) session.requestFinish("startup timeout");
            }
        }
        if (session.reason == null) return;
        var continuation = session.takeContinuation();
        // Clear identity before dispose: a late EOF/error cannot run again.
        videoSession = null;
        disposeVideoPlayer();
        runVideo = false;
        videoOver = true;
        inCutscene = false;
        #if sys
        setOnScripts("inCutscene", false);
        #end
        if (!endingSong) {
            removeVideoCover();
            camHUD.visible = videoHUDVisible;
        }
        if (session.reason == "completed" || session.reason == "skipped")
            Logger.info("Video cutscene " + session.name + ": " + session.reason);
        else Logger.warn("Video cutscene " + session.name + ": " + session.reason + "; continuing");
        if (continuation != null && !destroyingPlayState && FlxG.state == this) {
            continuation();
        }
    }

    function disposeVideoPlayer():Void {
        #if VIDEOS
        var player = video;
        video = null;
        if (player != null) {
            try { player.dispose(); } catch (error:Dynamic) { Logger.warn("Video disposal: " + error); }
            try { if (player.parent != null) player.parent.removeChild(player); } catch (error:Dynamic) { Logger.warn("Video removal: " + error); }
        }
        #end
    }

    function removeVideoCover():Void {
        if (black == null) return;
        remove(black, true);
        black.destroy();
        black = null;
    }

    function startAndEnd():Void {
        if (endingSong) completeSong();
        else startCountdown();
    }

	var startTimer:FlxTimer;
	var perfectMode:Bool = false;

	public var skipCountdown:Bool = false;
	public static var startOnTime:Float = 0;
	private var countdownPrepared:Bool = false;
	private var leavingForSong:Bool = false;
	private var countdownWaitingForFade:Bool = false;

	public function startCountdown():Void
	{
		if (startedCountdown || countdownPrepared || runVideo || endingSong || destroyingPlayState) return;
		countdownPrepared = true;
		Logger.debug("Countdown prepared for " + SONG.song);

		if (skipCountdown || startOnTime > 0 || (chartTestMode && chartSeekStart >= 0)) skipArrowStartTween = true;

		inCutscene = false;
		camHUD.visible = true;
        #if sys
        setOnScripts("inCutscene", false);
        #end

		generateStaticArrows(0);
		generateStaticArrows(1);

		talking = false;

		// Prepare strums now, so createPost and mod scripts still see them.
		// Start the rhythmic clock/timer only after the incoming fade is gone.
		if (system.StateTransition.isBusy()) {
			countdownWaitingForFade = true;
			Conductor.songPosition = -Conductor.crochet * 5;
			return;
		}
		beginCountdownClock();
	}

	private function beginCountdownClock():Void
	{
		if (startedCountdown) return;
		var wasWaiting = countdownWaitingForFade;
		countdownWaitingForFade = false;
        startedCountdown = true;
		if (wasWaiting)
			Conductor.songPosition = -Conductor.crochet * 5;
		else
			Conductor.songPosition -= Conductor.crochet * 5;

        // Start on the first update after createPost and the transition, not in create().
        if (chartTestMode && chartSeekStart >= 0) {
            Conductor.songPosition = chartSeekRestoreReady ? chartSeekTarget : 0;
            return;
        }

		var swagCounter:Int = 0;

		if(startOnTime < 0) startOnTime = 0;

		if (startOnTime > 0) {
			clearNotesBefore(startOnTime);
			setSongTime(startOnTime - 350);
			return;
		}
		else if (skipCountdown)
		{
			setSongTime(0);
			return;
		}

		#if sys
		callOnScripts('startCountdown', []);
        #end

		startTimer = new FlxTimer().start(Conductor.crochet / 1000, function(tmr:FlxTimer)
		{
			if (gf != null && tmr.loopsLeft % Math.round(gfSpeed * gf.danceEveryNumBeats) == 0 && !gf.stunned && gf.animation.curAnim != null && gf.animation.curAnim.name != null && !gf.animation.curAnim.name.startsWith("sing") && !gf.stunned)
			{
				gf.dance();
			}

			if (tmr.loopsLeft % boyfriend.danceEveryNumBeats == 0 && boyfriend.animation.curAnim != null && !boyfriend.animation.curAnim.name.startsWith('sing') && !boyfriend.stunned)
			{
				boyfriend.dance();
			}

			if (tmr.loopsLeft % dad.danceEveryNumBeats == 0 && dad.animation.curAnim != null && !dad.animation.curAnim.name.startsWith('sing') && !dad.stunned)
			{
			    dad.dance();
			}

			var introAssets:Map<String, Array<String>> = new Map<String, Array<String>>();
			introAssets.set('default', ['ready', "set", "go"]);
			introAssets.set('school', ['weeb/pixelUI/ready-pixel', 'weeb/pixelUI/set-pixel', 'weeb/pixelUI/date-pixel']);
			introAssets.set('schoolEvil', ['weeb/pixelUI/ready-pixel', 'weeb/pixelUI/set-pixel', 'weeb/pixelUI/date-pixel']);

			var introAlts:Array<String> = introAssets.get('default');
			var altSuffix:String = "";

			for (value in introAssets.keys())
			{
				if (value == curStage)
				{
					introAlts = introAssets.get(value);
					altSuffix = '-pixel';
				}
			}

			switch (swagCounter)
			{
				case 0:
					FlxG.sound.play(Paths.sound('intro3' + introSoundsSuffix), 0.6);
				case 1:
					var ready:FlxSprite = new FlxSprite().loadGraphic(Paths.image(introAlts[0]));
					ready.scrollFactor.set();
					ready.updateHitbox();

					if (curStage.startsWith('school'))
						ready.setGraphicSize(Std.int(ready.width * daPixelZoom));

					ready.cameras = [camOther];
					ready.screenCenter();
					add(ready);
					FlxTween.tween(ready, {y: ready.y += 100, alpha: 0}, Conductor.crochet / 1000, {
						ease: FlxEase.cubeInOut,
						onComplete: function(twn:FlxTween)
						{
							ready.destroy();
						}
					});
					FlxG.sound.play(Paths.sound('intro2' + introSoundsSuffix), 0.6);
				case 2:
					var set:FlxSprite = new FlxSprite().loadGraphic(Paths.image(introAlts[1]));
					set.scrollFactor.set();

					if (curStage.startsWith('school'))
						set.setGraphicSize(Std.int(set.width * daPixelZoom));

					set.cameras = [camOther];
					set.screenCenter();
					add(set);
					FlxTween.tween(set, {y: set.y += 100, alpha: 0}, Conductor.crochet / 1000, {
						ease: FlxEase.cubeInOut,
						onComplete: function(twn:FlxTween)
						{
							set.destroy();
						}
					});
					FlxG.sound.play(Paths.sound('intro1' + introSoundsSuffix), 0.6);
				case 3:
					var go:FlxSprite = new FlxSprite().loadGraphic(Paths.image(introAlts[2]));
					go.scrollFactor.set();

					if (curStage.startsWith('school'))
						go.setGraphicSize(Std.int(go.width * daPixelZoom));

					go.cameras = [camOther];
					go.updateHitbox();
					go.screenCenter();
					add(go);
					FlxTween.tween(go, {y: go.y += 100, alpha: 0}, Conductor.crochet / 1000, {
						ease: FlxEase.cubeInOut,
						onComplete: function(twn:FlxTween)
						{
							go.destroy();
						}
					});
					FlxG.sound.play(Paths.sound('introGo' + introSoundsSuffix), 0.6);
				case 4:
			}

			swagCounter += 1;
			// generateSong('fresh');
		}, 5);

		if (generatedMusic)
			notes.sort(FlxSort.byY, Config.downScroll ? FlxSort.ASCENDING : FlxSort.DESCENDING);
	}

	public function createCharacterGlow():Void{
		FlxTween.cancelTweensOf(characterGlow);
		FlxTween.cancelTweensOf(characterGlow.scale);

		characterGlow.loadGraphicFromSprite(boyfriend);
		characterGlow.setPosition(boyfriend.x, boyfriend.y);
		characterGlow.scale.set(boyfriend.scale.x, boyfriend.scale.y);
		characterGlow.antialiasing = boyfriend.antialiasing;
		characterGlow.visible = true;
		characterGlow.alpha = 0.3;

		FlxTween.tween(characterGlow.scale, {x: characterGlow.scale.x * 1.4, y: characterGlow.scale.y * 1.4}, (Conductor.crochet / 1000), {ease: FlxEase.quadOut});
		FlxTween.tween(characterGlow, {alpha: 0}, ((Conductor.crochet / 1000) / 2), {startDelay: ((Conductor.crochet / 1000) / 2)});
	}

	public function stageDarken():Void{
		FlxTween.cancelTweensOf(dimSprite);
		dimSprite.alpha = 0.75;
		FlxTween.tween(dimSprite, {alpha: 0}, 1, {startDelay: 0.2});
	}

	public function createBullet():Void{
		var bullet = new PicoBullet(boyfriend.x + 159, boyfriend.y + 127);
		add(bullet);
	}

    /** Special opponent actions take priority over automatic singing.
        Sustain segments must not restart the action or its sound/effect. */
    function playOpponentCanAction(note:Note):Bool {
        switch (note.noteType) {
            case "weekend-1-lightcan":
                if (!note.isSustainNote) {
                    dad.playAction("lightCan", true);
                    FlxG.sound.play(Paths.sound("Darnell_Lighter", "weekend1"));
                }
            case "weekend-1-kickcan":
                if (!note.isSustainNote) {
                    dad.playAction("kickCan", true);
                    FlxG.sound.play(Paths.sound("Kick_Can_UP", "weekend1"));
                    if (kickedCan != null) canKick();
                }
            case "weekend-1-kneecan":
                if (!note.isSustainNote) {
                    dad.playAction("kneeCan", true);
                    FlxG.sound.play(Paths.sound("Kick_Can_FORWARD", "weekend1"));
                    if (kickedCan != null) canKickForward();
                }
            default:
                return false;
        }
        return true;
    }

	public function canKick():Void{
		kickedCan.visible = true;
		kickedCan.playAnim("kickUp");
	}
	
	public function canKickSlow():Void{
		kickedCan.visible = true;
		kickedCan.playAnim("kickUpSlow");
	}

	public function canKickForward():Void{
		kickedCan.visible = true;
		kickedCan.playAnim("kickForward");
	}

	public function canHit():Void{
		kickedCan.visible = true;
		kickedCan.playAnim("hit");
	}

	public function canShot():Void{
		kickedCan.visible = true;
		kickedCan.playAnim("shot");
	}

	public function clearNotesBefore(time:Float)
	{
		var i:Int = unspawnNotes.length - 1;
		while (i >= 0) {
			var daNote:Note = unspawnNotes[i];
			if(daNote.strumTime - 350 < time)
			{
				daNote.active = false;
				daNote.visible = false;
				daNote.ignoreNote = true;

				daNote.kill();
				unspawnNotes.remove(daNote);
				daNote.destroy();
			}
			--i;
		}

		i = notes.length - 1;
		while (i >= 0) {
			var daNote:Note = notes.members[i];
			if(daNote.strumTime - 350 < time)
		    {
				daNote.active = false;
				daNote.visible = false;
				daNote.ignoreNote = true;

				daNote.kill();
				notes.remove(daNote, true);
				daNote.destroy();
			}
			--i;
		}
	}

	public function setSongTime(time:Float)
	{
		if(time < 0) time = 0;
        playerHoldEndMs = -1;

		FlxG.sound.music.pause();
		vocals.pause();

		if(FlxG.sound.music.time != time)
			FlxG.sound.music.time = time;
		FlxG.sound.music.play();

		if (Conductor.songPosition <= vocals.length)
		{
			vocals.time = time;
		}
		vocals.play();
		Conductor.songPosition = time;
		songTime = time;
	}

	var previousFrameTime:Int = 0;
	var lastReportedPlayheadPosition:Int = 0;
	var songTime:Float = 0;

    /** A replay is deliberately separated from gameplay (notes, HP, spawn and input).
        Managers are manually advanced on the historic clock, not the wall clock. */
    private function prepareChartSeek(time:Float):Float {
        var target = Math.max(0, Math.min(time, Math.max(0, FlxG.sound.music.length - 1)));
        FlxG.sound.music.onComplete = null;
        FlxG.sound.music.stop();
        if (vocals != null) vocals.stop();

        chartSeekTarget = target;
        chartSeekRestoreReady = false;
        // The arrows were already prepared by startCountdown in create().
        // The simulated history begins exactly at songStart, not countdown.
        startedCountdown = true;
        countdownWaitingForFade = false;
        isChartSeeking = true;
        seekReplayTimeline = new states.editors.charting.ChartTimeline(SONG.bpm, SONG.notes, SONG.tempoAutomation);
        seekReplayEvents = songEvents.copy();
        seekReplayEventIndex = 0;
        seekReplayStep = 1;
        seekReplayTime = 0;
        seekReplaySection = -1;
        seekReplayEffects = [];
        seekTweenManagerWasActive = FlxTween.globalManager.active;
        seekTimerManagerWasActive = FlxTimer.globalManager.active;
        seekManagersSuspended = true;
        FlxTween.globalManager.active = false;
        FlxTimer.globalManager.active = false;

        // A running song normally enables zoom decay. Emulate it during replay
        // so hundreds of older beat bumps do not accumulate on the camera.
        if (target > 0 && Config.camZooms) camZooming = true;
        #if sys
        seekStepScripts = [];
        for (script in scripts) {
            if (script == null || script.interp == null) continue;
            if (script.hasFunction("chartSeek")) continue;
            if (script.hasFunction("stepHit") || script.hasFunction("beatHit")) seekStepScripts.push(script);
        }
        setOnScripts("isChartSeeking", true);
        setOnScripts("chartSeekTarget", target);
        #end
        setSeekReplayClock(0);
        Logger.log("Chart seek: reconstructing history to " + target + " ms");
        return target;
    }

    public function finishChartSeekManagers():Void {
        if (seekManagersSuspended) {
            FlxTween.globalManager.active = seekTweenManagerWasActive;
            FlxTimer.globalManager.active = seekTimerManagerWasActive;
            seekManagersSuspended = false;
        }
        if (isChartSeeking) {
            isChartSeeking = false;
            #if sys
            setOnScripts("isChartSeeking", false);
            seekStepScripts = [];
            #end
        }
        seekReplayTimeline = null;
        seekReplayEvents = [];
    }

    private function setSeekReplayClock(time:Float):Void {
        Conductor.songPosition = time;
        Conductor.lastSongPos = time;
        songTime = time;
        curStep = Math.floor(seekReplayTimeline.stepAt(time) + 0.0000001);
        curBeat = Math.floor(curStep / 4);
        curSection = seekReplayTimeline.sectionAt(time);
        // Section BPM changes replace an earlier event BPM; other sections do not.
        if (Conductor.tempoMap != null) Conductor.syncTempo(time);
        else if (seekReplaySection != curSection) {
            if (seekReplaySection < 0 || (SONG.notes[curSection] != null && SONG.notes[curSection].changeBPM))
                Conductor.changeBPM(15000.0 / seekReplayTimeline.stepMs(curSection));
            seekReplaySection = curSection;
        }
        #if sys
        publishScriptTiming(curSection);
        #end
    }

    private function advanceSeekReplayClock(time:Float):Void {
        var dt = (time - seekReplayTime) / 1000;
        setSeekReplayClock(time);
        seekReplayTime = time;
        if (dt <= 0) return;

        // Global managers are suspended outside this method so replay spanning
        // several rendered frames cannot advance a timer twice.
        if (seekTimerManagerWasActive) {
            FlxTimer.globalManager.active = true;
            FlxTimer.globalManager.update(dt);
            FlxTimer.globalManager.active = false;
        }
        if (seekTweenManagerWasActive) {
            FlxTween.globalManager.active = true;
            FlxTween.globalManager.update(dt);
            FlxTween.globalManager.active = false;
        }
        updateCameraZoom(dt);
    }

    /** Dispatch each beat and step in the same order as MusicBeatState, but only
        to scripts lacking their own fast chartSeek hook. No note hits are faked. */
    private function replayScriptStep(step:Int):Void {
        curStep = step;
        curBeat = Math.floor(step / 4);
        #if sys
        publishScriptTiming(curSection);
        if (step % 4 == 0) {
            for (script in seekStepScripts) script.callFunction("beatHit", [curBeat]);
        }
        for (script in seekStepScripts) script.callFunction("stepHit", [step]);
        #end
        applyBuiltInStepEvents();
    }

    /** A merge of the chart event list and BPM-aware step boundaries. Ties
        dispatch JSON events before the step, like the live update. The 8 ms
        budget prevents a long list of earlier HScript calls blocking a frame. */
    private function restoreChartSeekEvents():Void {
        var deadline = haxe.Timer.stamp() + 0.008;
        var operations = 0;
        while (operations < 256 && (operations == 0 || haxe.Timer.stamp() < deadline)) {
            operations++;
            var event:ChartEvent = seekReplayEventIndex < seekReplayEvents.length
                ? seekReplayEvents[seekReplayEventIndex] : null;
            if (event != null && (Math.isNaN(event.strumtime) || event.event == null)) {
                seekReplayEventIndex++;
                continue;
            }
            var eventTime = event == null ? Math.POSITIVE_INFINITY : Math.max(0, event.strumtime);
            var stepTime = seekReplayTimeline.timeAt(seekReplayStep);
            // Bound every manager tick so delayed callbacks and tween chains
            // progress rather than all restarting at the eventual seek point.
            var nextTime = Math.min(chartSeekTarget, Math.min(eventTime, stepTime));
            if (nextTime > seekReplayTime + 0.000001) {
                advanceSeekReplayClock(Math.min(nextTime, seekReplayTime + 1000.0 / 30));
                continue;
            }
            if (event != null && eventTime <= chartSeekTarget && eventTime <= stepTime) {
                seekReplayEventIndex++;
                setSeekReplayClock(seekReplayTime);
                performEvent(event, true);
                continue;
            }
            if (stepTime <= chartSeekTarget) {
                setSeekReplayClock(seekReplayTime);
                replayScriptStep(seekReplayStep++);
                continue;
            }
            completeChartSeekRestore();
            return;
        }
    }

    private function completeChartSeekRestore():Void {
        setSeekReplayClock(chartSeekTarget);
        // Historical JSON events have been dispatched, including the target
        // boundary itself; the first live frame must not dispatch them again.
        songEvents = songEvents.filter(function(event) {
            return event != null && !Math.isNaN(event.strumtime) && event.strumtime > chartSeekTarget;
        });
        #if sys
        callOnScripts("chartSeek", [chartSeekTarget, curStep, curBeat]);
        #end
        if (!isCameraOnForcedPos && !inCutscene) {
            updateCameraAnchor();
            if (!isCameraOnForcedPos) snapCamFollowToPos(camFollow.x, camFollow.y);
        }
        updateModifierFrames();
        syncHealthHud(true);
        chartSeekRestoreReady = true;
        Logger.log("Chart seek: history restored, " + seekReplayEventIndex + " events / " + (seekReplayStep - 1) + " steps");
    }

    /** Old screen flashes/shakes are not replayed at full duration. If one
        overlaps the destination, schedule only the remaining visible duration. */
    private function rememberSeekCameraEffect(event:ChartEvent):Void {
        var kind = StringTools.trim(event.event).toLowerCase();
        var duration = Std.parseFloat(kind == "flash" ? event.variable1 : event.variable2);
        var remaining = duration - (chartSeekTarget - event.strumtime) / 1000;
        if (Math.isNaN(remaining) || remaining <= 0) return;
        seekReplayEffects = seekReplayEffects.filter(function(old) return old.event.toLowerCase() != kind);
        seekReplayEffects.push({
            event: event.event,
            strumtime: chartSeekTarget,
            variable1: kind == "flash" ? Std.string(remaining) : event.variable1,
            variable2: kind == "flash" ? event.variable2 : Std.string(remaining)
        });
    }

    private function startRestoredChartSong():Void {
        chartSeekStart = -1;
        Conductor.songPosition = chartSeekTarget;
        Conductor.lastSongPos = chartSeekTarget;
        songTime = chartSeekTarget;
        previousFrameTime = FlxG.game.ticks;
        lastReportedPlayheadPosition = Std.int(chartSeekTarget);

        paused = false;
        persistentUpdate = true;
        chartSeekAudioTarget = chartSeekTarget;
        chartSeekAudioWait = 0;
        chartSeekAudioRetried = false;
        chartSeekAudioPending = true;
        Logger.log("Chart seek: starting audio at " + chartSeekTarget + " ms");
        startChartSeekAudio(chartSeekTarget);
    }

    private function startChartSeekAudio(position:Float):Void {
        var music = FlxG.sound.music;
        if (music == null || music.length <= 0) throw "Chart seek: instrumental is not loaded";
        music.onComplete = null;
        music.stop();
        music.volume = 1;
        music.play(true, position);
        music.onComplete = endSong;
        if (vocals != null) {
            vocals.stop();
            if (SONG.needsVoices && position < vocals.length) vocals.play(true, position);
        }
    }

    /** Do not process notes/events against a backend's temporary zero playhead. */
    private function waitForChartSeekAudio(elapsed:Float):Bool {
        var music = FlxG.sound.music;
        var actual = music == null ? -1.0 : music.time;
        if (music != null && music.playing && !Math.isNaN(actual)
            && actual >= chartSeekAudioTarget - 80 && actual <= chartSeekAudioTarget + 1500) {
            chartSeekAudioPending = false;
            finishChartSeekManagers();
            for (effect in seekReplayEffects) performEvent(effect, false, false);
            seekReplayEffects = [];
            Conductor.songPosition = Math.max(chartSeekAudioTarget, actual);
            Conductor.lastSongPos = Conductor.songPosition;
            songTime = Conductor.songPosition;
            previousFrameTime = FlxG.game.ticks;
            lastReportedPlayheadPosition = Std.int(Conductor.songPosition);
            // ABot accesses the actual SoundChannel, so wait until it exists.
            if (abot != null) {
                abot.setAudioSource(music);
                abot.startVisualizer();
            }
            Logger.log("Chart seek: audio ready at " + actual + " ms");
            return true;
        }

        chartSeekAudioWait += elapsed;
        if (chartSeekAudioWait >= 0.6) {
            if (!chartSeekAudioRetried) {
                chartSeekAudioRetried = true;
                chartSeekAudioWait = 0;
                Logger.log("Warn: chart seek audio not ready; retrying " + chartSeekAudioTarget + " ms");
                startChartSeekAudio(chartSeekAudioTarget);
            } else {
                Logger.log("Error: chart seek audio did not reach " + chartSeekAudioTarget + " ms (actual " + actual + ")");
                returnToChartEditor();
            }
        }
        return false;
    }

	function startSong():Void
	{
        var seeking = chartTestMode && chartSeekStart >= 0;
        Logger.info("Starting song: " + SONG.song + (seeking ? " (seek to " + chartSeekStart + " ms)" : ""));
        var seekPosition:Float = 0;
		startingSong = false;

		previousFrameTime = FlxG.game.ticks;
		lastReportedPlayheadPosition = 0;

        if (seeking) Logger.log("Chart seek: loading instrumental");
		if (!paused)
			FlxG.sound.playMusic(Paths.inst(PlayState.SONG.song), seeking ? 0 : 1, false);
        if (seeking && (FlxG.sound.music == null || FlxG.sound.music.length <= 0))
            throw "Chart seek: instrumental is not loaded";
        if (chartTestMode) chartTestLength = FlxG.sound.music.length;
        if (seeking) {
            seekPosition = prepareChartSeek(chartSeekStart);
        } else {
            FlxG.sound.music.onComplete = endSong;
            vocals.play();
            if (abot != null) {
                abot.setAudioSource(FlxG.sound.music);
                abot.startVisualizer();
            }
        }

		if (curStage == "phillyStreets" && !rainIntensityExplicit)
            setRainIntensity(rainInensityEnd, FlxG.sound.music.length / 1000);

		if(!seeking && startOnTime > 0)
		{
			setSongTime(startOnTime - 500);
		}
		startOnTime = 0;

		if(paused) {
			FlxG.sound.music.pause();
			vocals.pause();
		}

		#if desktop
		// Song duration in a float, useful for the time left feature
		songLength = FlxG.sound.music.length;

		// Updating Discord Rich Presence (with Time Left)
		DiscordClient.changePresence(detailsText, SONG.song + " (" + storyDifficultyText + ")", iconRPC, true, seeking ? Math.max(0, songLength - seekPosition) : songLength);
		#end

		#if sys
		callOnScripts('songStart', []);
        #end
        // A seek begins reconstruction from 0 here. The update loop restores
        // history in batches, reveals the state and only then starts playback.
	}

	var debugNum:Int = 0;

	private function generateSong(dataPath:String):Void
	{
		var songData = SONG;
        initialNoteSkin = game.NoteSkin.forSong(songData);
        noteSkin = initialNoteSkin;
        // Parse and load event atlases during loading, not on the beat.
        // Zero-time visual events determine the art from the very first frame
        // (including the countdown), before any notes/receptors are constructed.
        for (event in songEvents) if (game.NoteSkin.isChangeEvent(event.event)) {
            var id = game.NoteSkin.eventSkinId(event);
            if (game.NoteSkin.isLoadable(id)) game.NoteSkin.load(id);
            if (event.strumtime <= 0) changeNoteSkin(id);
        }
        Logger.info("Starting noteskin: " + (noteSkin == null ? "vanilla" : noteSkin.id));
        initializeNativeNoteActions();
		Conductor.changeBPM(songData.bpm);
        Conductor.syncTempo(0);

		curSong = songData.song;

		if (SONG.needsVoices)
			vocals = new FlxSound().loadEmbedded(Paths.voices(PlayState.SONG.song));
		else
			vocals = new FlxSound();

		FlxG.sound.list.add(vocals);

		notes = new FlxTypedGroup<Note>();
		add(notes);

		var noteData:Array<SwagSection>;

		// NEW SHIT
		noteData = songData.notes;

		var playerCounter:Int = 0;

        var combatHeads:Int = 0;
        var combatIgnored:Int = 0;
        var combatKinds:Map<String, Bool> = new Map();
        var combatIgnoredKinds:Map<String, Bool> = new Map();
		var daBeats:Int = 0; // Not exactly representative of 'daBeats' lol, just how much it has looped
		for (section in noteData)
		{
			var coolSection:Int = Std.int(section.lengthInSteps / 4);

			for (songNotes in section.sectionNotes)
			{
				var daStrumTime:Float = songNotes[0];
                // Skip entire earlier note/hold chains at generation time, so no misses
                // or dangling sustain parents occur when starting mid-chart.
                if (chartTestMode && chartSeekStart >= 0 && daStrumTime < chartSeekStart) continue;
				var daNoteData:Int = Std.int(songNotes[1] % 4);
				var gottaHitNote:Bool = section.mustHitSection;

				if (songNotes[1] > 3)
				{
					gottaHitNote = !section.mustHitSection;
				}

				var noteType:String = "";
				if (songNotes.length > 3 && Std.isOfType(songNotes[3], String))
				{
					noteType = StringTools.trim(cast songNotes[3]);
				}

				var oldNote:Note;
				if (unspawnNotes.length > 0)
					oldNote = unspawnNotes[Std.int(unspawnNotes.length - 1)];
				else
					oldNote = null;

				var swagNote:Note = new Note(daStrumTime, daNoteData, oldNote, false, noteType, curStage, null, null, noteSkin);
                if (resolveCombatNoteType(noteType) != null) {
                    combatHeads++;
                    combatKinds.set(noteType, true);
                    if (swagNote.ignoreNote) {
                        combatIgnored++;
                        combatIgnoredKinds.set(noteType, true);
                    }
                }
				swagNote.sustainLength = songNotes[2];
				swagNote.scrollFactor.set(0, 0);

				var sustainTimes = SustainMath.segmentTimes(daStrumTime, swagNote.sustainLength, 15000.0 / songData.bpm, Conductor.tempoMap);
				unspawnNotes.push(swagNote);

				for (segmentTime in sustainTimes)
				{
					oldNote = unspawnNotes[Std.int(unspawnNotes.length - 1)];

					var segmentSpacing = segmentTime - oldNote.strumTime;
					var sustainNote:Note = new Note(segmentTime, daNoteData, oldNote, true, noteType, curStage, segmentSpacing, SONG.speed, noteSkin);
					sustainNote.scrollFactor.set();
					unspawnNotes.push(sustainNote);

					sustainNote.mustPress = gottaHitNote;

					if (sustainNote.mustPress)
					{
						sustainNote.x += FlxG.width / 2; // general offset
					}
					else if(middleScrollEnabled())
					{
						swagNote.x += 310;
					}
				}

				swagNote.mustPress = gottaHitNote;

				if (swagNote.mustPress)
				{
					swagNote.x += FlxG.width / 2; // general offset
				}
				else if(middleScrollEnabled())
				{
					swagNote.x += 310;
				}
			}
			daBeats += 1;
		}

		unspawnNotes.sort(sortByShit);
        // Keep the last playable HEAD, independent of automatic sustain ticks.
        for (note in unspawnNotes) if (!note.isSustainNote && !note.ignoreNote)
            combatLastHeadTime = Math.max(combatLastHeadTime,note.strumTime);

		generatedMusic = true;
		Logger.success("Chart generated: " + noteData.length + " sections, " + unspawnNotes.length
			+ " note sprites (including sustains), voices=" + SONG.needsVoices);
        if (combatHeads > 0) {
            var kinds = [for (id in combatKinds.keys()) id];
            Logger.info("Combat chart: " + combatHeads + " recognized heads / "
                + kinds.length + " note types");
            if (combatIgnored > 0) {
                var ignoredKinds = [for (id in combatIgnoredKinds.keys()) id];
                Logger.warn("Combat chart: " + combatIgnored + " heads have ignoreNote=true; check note skin JSON: "
                    + ignoredKinds.join(", "));
            }
        }
	}

	function sortByShit(Obj1:Note, Obj2:Note):Int
	{
		return FlxSort.byValues(FlxSort.ASCENDING, Obj1.strumTime, Obj2.strumTime);
	}

	public var skipArrowStartTween:Bool = false; 

	private inline function middleScrollEnabled():Bool
	{
		// Force Middle Scroll on the Philly Blazin stage, while keeping the user's setting elsewhere.
		return Config.middleScroll || curStage == "phillyBlazin";
	}

	private function generateStaticArrows(player:Int):Void
	{
		var strumLineX:Float = middleScrollEnabled() ? -278 : 48;
		var strumLineY:Float = Config.downScroll ? (FlxG.height - 150) : 50;
		for (i in 0...4)
		{
			// FlxG.log.add(i);
			var babyArrow:FlxSprite = StrumVisuals.create(strumLineX, strumLineY, i, curStage, noteSkin, true);

			#if sys
		    setOnScripts("babyArrow", babyArrow);
			callOnScripts('generateStaticArrows', [player]);
			#end

			babyArrow.updateHitbox();
			babyArrow.scrollFactor.set();

			var originY = babyArrow.y;
			var targetAlpha:Float = 1;
			if (player < 1)
			{
				if (middleScrollEnabled()) targetAlpha = 0;
			}

			if (!isStoryMode && !skipArrowStartTween)
			{
				var posAddition = Config.downScroll ? -50 : 50;
				babyArrow.y += posAddition;
				babyArrow.alpha = 0;
				FlxTween.tween(babyArrow, {y: babyArrow.y - posAddition, alpha: targetAlpha}, 1, {ease: FlxEase.circOut, startDelay: 0.5 + (0.2 * i)});
			}
			else
				babyArrow.alpha = targetAlpha;

			babyArrow.ID = i;
            var modifierArrow:ModifierStrum=cast babyArrow;
            modifierArrow.modifier=modifierManager.lane(player==1,i);
            modifierArrow.customSkin=noteSkin!=null;

			if (player == 1) {
				playerStrums.add(babyArrow);
			} else {
				if(middleScrollEnabled()) {
					babyArrow.x += 310;
				}
				dadStrums.add(babyArrow);
			}

			babyArrow.animation.play('static');
			babyArrow.x += 50;
			babyArrow.x += ((FlxG.width / 2) * player);

			playerStrums.forEach(function(spr:FlxSprite)
			{
				if (noteSkin != null) StrumVisuals.align(spr, curStage, noteSkin);
                else spr.centerOffsets();
			});

			dadStrums.forEach(function(spr:FlxSprite)
			{
				if (noteSkin != null) StrumVisuals.align(spr, curStage, noteSkin);
                else spr.centerOffsets();
			});

            #if sys
            system.python.PythonScript.registerStrum(babyArrow,babyArrow.x,originY,targetAlpha);
            #end
			strumLineNotes.add(babyArrow);
		}
	}

	function tweenCamIn():Void
	{
		FlxTween.tween(FlxG.camera, {zoom: 1.3}, (Conductor.stepCrochet * 4 / 1000), {ease: FlxEase.elasticInOut});
	}

	override public function openSubState(SubState:FlxSubState)
	{
        if (isChartSeeking) {
            if (SubState != null) SubState.destroy();
            return;
        }
		if (paused)
		{
			if (FlxG.sound.music != null)
			{
				FlxG.sound.music.pause();
				vocals.pause();
			}

			if (startTimer != null && !startTimer.finished)
				startTimer.active = false;
		}

		if (SubState != null) Logger.info("Opening gameplay substate: " + Type.getClassName(Type.getClass(SubState))
			+ " at " + Std.int(Conductor.songPosition) + " ms");
		super.openSubState(SubState);
	}

	override public function closeSubState()
	{
		if (paused)
		{
			if (FlxG.sound.music != null && !startingSong)
			{
				resyncVocals();
			}

			if (startTimer != null && !startTimer.finished)
				startTimer.active = true;

			FlxTimer.globalManager.forEach(function(tmr:FlxTimer) if(!tmr.finished) tmr.active = true);
			FlxTween.globalManager.forEach(function(twn:FlxTween) if(!twn.finished) twn.active = true);

			paused = false;
			Logger.info("Gameplay resumed at " + Std.int(Conductor.songPosition) + " ms");

			#if desktop
			if (startTimer == null || startTimer.finished)
			{
				DiscordClient.changePresence(detailsText, SONG.song + " (" + storyDifficultyText + ")", iconRPC, true, songLength - Conductor.songPosition);
			}
			else
			{
				DiscordClient.changePresence(detailsText, SONG.song + " (" + storyDifficultyText + ")", iconRPC);
			}
			#end
		}

		super.closeSubState();
	}

	override public function onFocus():Void
	{
		#if desktop
		if (health > 0 && !paused)
		{
			if (Conductor.songPosition > 0.0)
			{
				DiscordClient.changePresence(detailsText, SONG.song + " (" + storyDifficultyText + ")", iconRPC, true, songLength - Conductor.songPosition);
			}
			else
			{
				DiscordClient.changePresence(detailsText, SONG.song + " (" + storyDifficultyText + ")", iconRPC);
			}
		}
		#end

		super.onFocus();
	}
	
	override public function onFocusLost():Void
	{
		#if desktop
		if (health > 0 && !paused)
		{
			DiscordClient.changePresence(detailsPausedText, SONG.song + " (" + storyDifficultyText + ")", iconRPC);
		}
		#end

		super.onFocusLost();
	}

	function resyncVocals():Void
	{
        if (FlxG.sound.music == null || vocals == null || chartSeekAudioPending) return;
		vocals.pause();

		FlxG.sound.music.play();
		Conductor.songPosition = FlxG.sound.music.time;
        if (!startedInChartEditor || (SONG.needsVoices && Conductor.songPosition < vocals.length)) {
            vocals.time = Conductor.songPosition;
            vocals.play();
        }
        if (startedInChartEditor) {
            songTime = Conductor.songPosition;
            Conductor.lastSongPos = Conductor.songPosition;
            previousFrameTime = FlxG.game.ticks;
        }
	}

	function calculateRatingPercent():Float {
		var totalNotes = songHits + songMisses;
		if (totalNotes <= 0) return -1;

		var accuracyy = songHits / totalNotes;

		if (Math.isNaN(accuracyy) || accuracyy < 0)
			return -1;

		return FlxMath.roundDecimal(accuracyy * 100, 2);
	}

	function funnyRatingText(ratingPercent:Float):String {
		var validRatings:Array<Dynamic> = [
			['Sick', 100],
			['Good', 85],
			['Bad', 65],
			['Shit', 40],
			['Bruh', 25]
		];

		if (ratingPercent != -1) {
			for (i in 0...validRatings.length) {
				if (validRatings[i + 1] != null && (ratingPercent > validRatings[i + 1][1] && ratingPercent <= validRatings[i][1]) || validRatings[i + 1] == null && ratingPercent <= validRatings[i][1]) {
					return '$ratingPercent% - ' + validRatings[i][0];
				}
			}
		}

		return 'N/A';
	}

	var crap:Float = 0;
	public static var tankmangood:Int = 0;

	public var paused:Bool = false;
	var startedCountdown:Bool = false;
	var canPause:Bool = true;

    /** Update the visual health and icon layout without ticking gameplay.
        forceValue is only needed before the normal FlxBar.update has run. */
    private function syncHealthHud(forceValue:Bool = false):Void {
        if (healthBar == null) return;
        if (forceValue) healthBar.value = health;

        var percent:Float = healthBar.percent;
        var edge:Float = healthBar.x + healthBar.width * (1 - percent / 100);
        var iconOffset:Int = 26;

        if (iconP1 != null) {
            iconP1.x = edge - iconOffset;
            if (iconP1.animation.curAnim != null)
                iconP1.animation.curAnim.curFrame = percent < 20 ? 1 : 0;
        }
        if (iconP2 != null) {
            iconP2.x = edge - (iconP2.width - iconOffset);
            if (iconP2.animation.curAnim != null)
                iconP2.animation.curAnim.curFrame = percent > 80 ? 1 : 0;
        }
    }

	override public function update(elapsed:Float)
	{
        // Compose after ordinary camera logic; never feed the previous visual
        // overlay back into HScript, character tracking or beat zoom decay.
        cinematicOverlay.remove();
        missPressThisFrame = false;
		// SONG already refers to the next story chart during its outgoing fade.
		if (leavingForSong) {
			if (system.StateTransition.isBusy()) return;
			leavingForSong = false;
		}
        if (runVideo) {
            updateVideoCutscene(elapsed);
            return;
        }
        if (endingSong) return;
        if (chartTestMode && chartSeekStart >= 0) {
            if (FlxG.keys.justPressed.ESCAPE) {
                returnToChartEditor();
                return;
            }
            // Reconstruct under the transition's black cover. Do not process
            // notes/events via the regular update or start the real audio yet.
            try {
                if (!chartSeekRestoreReady) {
                    if (!isChartSeeking) startSong();
                    restoreChartSeekEvents();
                } else if (!system.StateTransition.isBusy()) {
                    if (!startedCountdown) beginCountdownClock();
                    startRestoredChartSong();
                }
                syncHealthHud(true);
                if (chartSeekRestoreReady) applyCameraCinematics();
            } catch (error:Dynamic) {
                Logger.log("Error: chart seek restoration: " + error);
                returnToChartEditor();
            }
            return;
        }
		if (countdownWaitingForFade && !system.StateTransition.isBusy())
			beginCountdownClock();
        if (chartSeekAudioPending) {
            syncHealthHud(true);
            try {
                if (!waitForChartSeekAudio(elapsed)) {
                    // The audio backend may briefly report zero; keep the restored
                    // shot visible at the target, not at the beginning of the song.
                    if (chartSeekAudioPending) applyCameraCinematics();
                    return;
                }
            } catch (error:Dynamic) {
                Logger.log("Error: chart seek audio: " + error);
                returnToChartEditor();
                return;
            }
        }
        // Keep the same timing source even if the player disables editor mode.
        // Never step backwards over the restored boundary on audio startup.
        if ((startedInChartEditor || Conductor.tempoMap != null) && !startingSong && !paused && FlxG.sound.music != null && FlxG.sound.music.playing)
            Conductor.songPosition = startedInChartEditor ? Math.max(chartSeekTarget, FlxG.sound.music.time) : FlxG.sound.music.time;
        Conductor.syncTempo(Conductor.songPosition);

		#if !debug
		perfectMode = false;
		#end

        if (!startingSong && !inCutscene && !paused && generatedMusic && FlxG.sound.music != null && FlxG.sound.music.playing) {
            var eventPosition = Math.isFinite(Conductor.songPosition) ? Conductor.songPosition : FlxG.sound.music.time;
            while (songEvents.length > 0 && eventPosition >= songEvents[0].strumtime) {
                // Remove before callbacks (scripts may request another state).
                var event = songEvents.shift();
                performEvent(event);
            }
        }


		if (FlxG.keys.justPressed.NINE)
		{
			if (iconP1.animation.curAnim.name == 'bf-old')
				iconP1.animation.play(SONG.player1);
			else
				iconP1.animation.play('bf-old');
		}

		switch (curStage)
		{
			case 'philly':
				if (trainMoving)
				{
					trainFrameTiming += elapsed;

					if (trainFrameTiming >= 1 / 24)
					{
						updateTrainPos();
						trainFrameTiming = 0;
					}
				}
				// phillyCityLights.members[curLight].alpha -= (Conductor.crochet / 1000) * FlxG.elapsed;
			case 'tank':
				moveTank();
            case 'phillyBlazin':
                if (lightningActive && !inCutscene && !paused) {
                    lightningTimer -= elapsed;
                    if (lightningTimer <= 0) {
                        triggerLightning();
                        lightningTimer = FlxG.random.float(7, 15);
                    }
                }
		}

		Conductor.syncTempo(Conductor.songPosition);
		#if sys
		callOnScripts("update", [elapsed]);
		#end

        if (runVideo || endingSong) return;
        // Native modchart notes must continue to update their input flags even off-screen.
        if (modifierManager.used && notes!=null) notes.forEachAlive(function(n:Note) n.active=true);
		super.update(elapsed);
        if (runVideo || endingSong) return;

		accuracy = calculateRatingPercent();

		scoreTxt.text = "Score:" + songScore + " / Misses:" + songMisses + " / Accuracy:" + funnyRatingText(accuracy);

		if (!startingSong)
		{
			if (FlxG.sound.music != null && FlxG.sound.music.playing)
			{
				if (Config.botplay)
				{
					botplayTxt.screenCenter(X);
					crap += SONG.bpm * elapsed;
					botplayTxt.alpha = 1 - Math.sin((3.14 * crap) / SONG.bpm);
				}
				else
				{
					botplayTxt.screenCenter(X);
					botplayTxt.alpha = 0;
				}
			}
		}
		else
		{
			botplayTxt.screenCenter(X);
			botplayTxt.alpha = 0;
		}

		if (controls.PAUSE && startedCountdown && canPause)
		{
			persistentUpdate = false;
			persistentDraw = true;
			paused = true;

		    if (curStage == "phillyBlazin" && lightningSound != null && lightningSound.playing) {
		    	unpauseSoundCheck = true;
		    	lightningSound.pause();
		    }

			#if sys
		    callOnScripts("pause", []);
			#end

			FlxTimer.globalManager.forEach(function(tmr:FlxTimer) if(!tmr.finished) tmr.active = false);
			FlxTween.globalManager.forEach(function(twn:FlxTween) if(!twn.finished) twn.active = false);

		    if(FlxG.sound.music != null) {
		    	FlxG.sound.music.pause();
		    	vocals.pause();
		    }

			if (goToPause)
			    openSubState(new PauseSubState(boyfriend.getScreenPosition().x, boyfriend.getScreenPosition().y));
		
			#if desktop
			DiscordClient.changePresence(detailsPausedText, SONG.song + " (" + storyDifficultyText + ")", iconRPC);
			#end
		}

        if (startedInChartEditor && paused) {
            applyCameraCinematics();
            return;
        }
		if (FlxG.keys.justPressed.SEVEN)
		{
            if (chartTestMode) { returnToChartEditor(); return; }
			FlxG.switchState(new states.editors.charting.ChartingEditorState());

			#if desktop
			DiscordClient.changePresence("Chart Editor", null, null, true);
			#end
		}

		// FlxG.watch.addQuick('VOL', vocals.amplitudeLeft);
		// FlxG.watch.addQuick('VOLRight', vocals.amplitudeRight);

		iconP1.scale.set(FlxMath.lerp(iconP1.scale.x, 1, 0.2), FlxMath.lerp(iconP1.scale.y, 1, 0.2));
		iconP2.scale.set(FlxMath.lerp(iconP2.scale.x, 1, 0.2), FlxMath.lerp(iconP2.scale.y, 1, 0.2));

		if (health > 2)
			health = 2;

        syncHealthHud();

		if (startedCountdown && (startingSong || (!startedInChartEditor && Conductor.tempoMap == null)))
		{
			Conductor.songPosition += FlxG.elapsed * 1000;
		}

		if (startingSong)
		{
			if (startedCountdown && Conductor.songPosition >= 0)
				startSong();
			else if(!startedCountdown)
				Conductor.songPosition = -Conductor.crochet * 5;
		}
		else
		{
			if (!paused)
			{
				songTime += FlxG.game.ticks - previousFrameTime;
				previousFrameTime = FlxG.game.ticks;

				// Interpolation type beat
				if (Conductor.lastSongPos != Conductor.songPosition)
				{
					songTime = (songTime + Conductor.songPosition) / 2;
					Conductor.lastSongPos = Conductor.songPosition;
					// Conductor.songPosition += FlxG.elapsed * 1000;
					// trace('MISSED FRAME');
				}
			}

			// Conductor.lastSongPos = FlxG.sound.music.time;
		}

		if (generatedMusic)
			notes.sort(FlxSort.byY, Config.downScroll ? FlxSort.ASCENDING : FlxSort.DESCENDING);

        if (generatedMusic && !paused)
            updateCameraAnchor();

        if (!paused) updateCameraZoom(elapsed);

		FlxG.watch.addQuick("beatShit", curBeat);
		FlxG.watch.addQuick("stepShit", curStep);

		if (curSong == 'Fresh')
		{
			switch (curBeat)
			{
				case 16:
					camZooming = true;
					gfSpeed = 2;
				case 48:
					gfSpeed = 1;
				case 80:
					gfSpeed = 2;
				case 112:
					gfSpeed = 1;
				case 163:
					// FlxG.sound.music.stop();
					// FlxG.switchState(new TitleState());
			}
		}

		if (curSong == 'Bopeebo')
		{
			switch (curBeat)
			{
				case 128, 129, 130:
					vocals.volume = 0;
					// FlxG.sound.music.stop();
					// FlxG.switchState(new PlayState());
			}
		}
		// better streaming of shit

		if (health <= 0)
		{
			boyfriend.stunned = true;

			persistentUpdate = false;
			persistentDraw = false;
			paused = true;

			vocals.stop();
			FlxG.sound.music.stop();

			FlxTimer.globalManager.clear();
			FlxTween.globalManager.clear();

            if (curStage == "phillyStreets") {
				camGame.setFilters([]);
                camGame.filtersEnabled = false;
			}

			#if sys
            callOnScripts('gameOver', []);
			#end

			deathCounter += 1;

			FlxTimer.globalManager.forEach(function(tmr:FlxTimer) if(!tmr.finished) tmr.active = false);
			FlxTween.globalManager.forEach(function(twn:FlxTween) if(!twn.finished) twn.active = false);

			if (goToGameOver)
			    openSubState(new GameOverSubstate(boyfriend.getScreenPosition().x, boyfriend.getScreenPosition().y));

			// FlxG.switchState(new GameOverState(boyfriend.getScreenPosition().x, boyfriend.getScreenPosition().y));
			
			#if desktop
			// Game Over doesn't get his own variable because it's only used here
			DiscordClient.changePresence("Game Over - " + detailsText, SONG.song + " (" + storyDifficultyText + ")", iconRPC);
			#end
		}

        // Use the same song position as the note geometry (the normal clock can
        // advance after super.update, and songStart may set initial modifiers).
        updateModifierFrames();
		var roundedSpeed:Float = FlxMath.roundDecimal(SONG.speed, 2);
		if (unspawnNotes[0] != null)
		{
			var time:Float = 1500;
			if(roundedSpeed < 1) time /= Math.max(0.05,roundedSpeed);
            if (modifierManager.used) time=Math.max(time,Math.min(12000,1500/Math.max(0.05,roundedSpeed*modifierManager.minimumSpeed)));

			while (unspawnNotes.length > 0 && unspawnNotes[0].strumTime - Conductor.songPosition < time)
			{
				var dunceNote:Note = unspawnNotes[0];
                dunceNote.applyNoteSkin(noteSkin);
				notes.add(dunceNote);

				var index:Int = unspawnNotes.indexOf(dunceNote);
				unspawnNotes.splice(index, 1);
			}
		}

		if (generatedMusic)
		{
			if (!inCutscene) {
				if(!Config.botplay) {
					keyShit();
				}
			}

			notes.forEachAlive(function(daNote:Note)
			{
				if (Config.botplay) {
					if(daNote.mustPress) {
					    if(daNote.isSustainNote) {
						    if(daNote.canBeHit && !daNote.tooLate && !daNote.wasGoodHit && !daNote.ignoreNote) {
							    goodNoteHit(daNote);
						    }
					    } else if(daNote.strumTime <= Conductor.songPosition || (daNote.isSustainNote && daNote.canBeHit && daNote.mustPress && !daNote.tooLate && !daNote.wasGoodHit) && !daNote.ignoreNote) {
						    goodNoteHit(daNote);
					    }
				    }

		            playerStrums.forEach(function(spr:FlxSprite)
		            {
			            if (spr.animation.curAnim.name == 'confirm' && !curStage.startsWith('school'))
			            {
				            spr.centerOffsets();
				            spr.offset.x -= 13;
				            spr.offset.y -= 13;
			            }
			            else
				            spr.centerOffsets();
		            });
				}

                // Botplay may already have destroyed a hit tap above.
                if (!daNote.alive || !daNote.exists) return;
				if (!modifierManager.used && daNote.y > FlxG.height)
				{
					daNote.active = false;
					daNote.visible = false;
				}
				else
				{
					daNote.visible = true;
					daNote.active = true;
				}

				var strumX:Float = 0;
				var strumY:Float = 0;

				if(daNote.mustPress) {
					strumX = playerStrums.members[daNote.noteData].x;
					strumY = playerStrums.members[daNote.noteData].y;
				} else {
					strumX = dadStrums.members[daNote.noteData].x;
					strumY = dadStrums.members[daNote.noteData].y;
				}

                var modLane=modifierManager.lane(daNote.mustPress,daNote.noteData);
                var customTravel=modifierManager.used && modLane.modifiedTravel;
                if (!customTravel) daNote.restoreModifierSustain();
                if (!customTravel && Conductor.tempoMap != null && daNote.isSustainNote && !daNote.hasTypeVisual)
                    daNote.fitSkinSustain(roundedSpeed, true);
                // Lane positions are virtual: direct receptor properties remain the base layout.
                strumX+=modLane.x;
                strumY+=modLane.y;
				strumX += daNote.offsetX;
				strumY += daNote.offsetY;

				daNote.x = strumX;
                #if sys
                daNote.x += system.python.PythonScript.noteWaveX(daNote,Conductor.songPosition);
                #end

				var center:Float = strumY + Note.swagWidth / 2;
				var isEnd = daNote.isSustainNote && daNote.animation.curAnim != null && daNote.animation.curAnim.name.endsWith('end');
				daNote.y = SustainMath.noteY(strumY, Conductor.songPosition, daNote.strumTime, roundedSpeed,
					Config.downScroll, daNote.isSustainNote, isEnd, SONG.bpm, daNote.usesPixelArt(), Note.swagWidth);

                if (customTravel) {
                    var remaining=daNote.strumTime-Conductor.songPosition;
                    if (!daNote.isSustainNote) daNote.y=strumY+modLane.travel(remaining,roundedSpeed);
                    else {
                        // Both endpoints are evaluated by the same scroll function. This keeps
                        // adjacent ticks joined during speed ramps and direction changes.
                        var previous=daNote.prevNote==null ? remaining : daNote.prevNote.strumTime-Conductor.songPosition;
                        var endY=center+modLane.travel(remaining,roundedSpeed);
                        var startY=center+modLane.travel(previous,roundedSpeed);
                        var length=Math.max(0.001,Math.abs(endY-startY));
                        daNote.fitModifierSustain(length,modLane.effectiveDown);
                        daNote.y=Math.min(startY,endY);
                        var clipAllowed=(daNote.mustPress || !daNote.ignoreNote)
                            && (!daNote.mustPress || daNote.wasGoodHit || (daNote.prevNote!=null && daNote.prevNote.wasGoodHit && !daNote.canBeHit));
                        if (clipAllowed && previous<0) {
                            var remainingLength=remaining<=0?0:Math.min(length,Math.abs(endY-center));
                            var rows=Math.max(0.001,Math.min(daNote.frameHeight,remainingLength/Math.max(0.001,daNote.scale.y)));
                            daNote.clipRect=new FlxRect(0,daNote.frameHeight-rows,daNote.frameWidth,rows);
                        } else if (daNote.clipRect!=null) daNote.clipRect=null;
                    }
                } else if (daNote.isSustainNote && (daNote.noteSkin != null || (Conductor.tempoMap != null && !daNote.hasTypeVisual))) {
                    daNote.fitSkinSustain(roundedSpeed, Conductor.tempoMap != null);
                    var endY = center + (Config.downScroll ? 1 : -1)
                        * 0.45 * (Conductor.songPosition - daNote.strumTime) * roundedSpeed;
                    // Each tick covers [previous tick, this tick], including the last partial step.
                    daNote.y = Config.downScroll ? endY : endY - daNote.height;
                    var clipAllowed = (daNote.mustPress || !daNote.ignoreNote)
                        && (!daNote.mustPress || daNote.wasGoodHit || (daNote.prevNote.wasGoodHit && !daNote.canBeHit));
                    if (clipAllowed) {
                        var remaining = Config.downScroll ? center - daNote.y : daNote.y + daNote.height - center;
                        var rows = Math.max(0.001, Math.min(daNote.frameHeight, remaining / daNote.scale.y));
                        if (rows < daNote.frameHeight)
                            daNote.clipRect = new FlxRect(0, daNote.frameHeight - rows, daNote.frameWidth, rows);
                        else if (daNote.clipRect != null) daNote.clipRect = null;
                    } else if (daNote.clipRect != null) daNote.clipRect = null;
                } else if (Config.downScroll) {
					if (daNote.isSustainNote) {

						if(daNote.mustPress || !daNote.ignoreNote)
						{
							if(daNote.y - daNote.offset.y * daNote.scale.y + daNote.height >= center
								&& (!daNote.mustPress || (daNote.wasGoodHit || (daNote.prevNote.wasGoodHit && !daNote.canBeHit))))
							{
								var swagRect = new FlxRect(0, 0, daNote.frameWidth, daNote.frameHeight);
								swagRect.height = (center - daNote.y) / daNote.scale.y;
								swagRect.y = daNote.frameHeight - swagRect.height;
								daNote.clipRect = swagRect;
							}
						}
					}
				} else {

					if(daNote.mustPress || !daNote.ignoreNote)
					{
						if (daNote.isSustainNote
							&& daNote.y + daNote.offset.y * daNote.scale.y <= center
							&& (!daNote.mustPress || (daNote.wasGoodHit || (daNote.prevNote.wasGoodHit && !daNote.canBeHit))))
						{
							var swagRect = new FlxRect(0, 0, daNote.width / daNote.scale.x, daNote.height / daNote.scale.y);
							swagRect.y = (center - daNote.y) / daNote.scale.y;
							swagRect.height -= swagRect.y;
							daNote.clipRect = swagRect;
						}
					}
				}

				if (daNote.mustPress) {
					daNote.visible = playerStrums.members[Math.floor(Math.abs(daNote.noteData))].visible;
					daNote.alpha = playerStrums.members[Math.floor(Math.abs(daNote.noteData))].alpha;
				} else if (!daNote.wasGoodHit) {
					daNote.visible = dadStrums.members[Math.floor(Math.abs(daNote.noteData))].visible;
					daNote.alpha = dadStrums.members[Math.floor(Math.abs(daNote.noteData))].alpha;
				}

				var strum = daNote.mustPress ? playerStrums.members[daNote.noteData] : dadStrums.members[daNote.noteData];
				if (middleScrollEnabled())
				{
					if (daNote.isSustainNote)
					{
						daNote.alpha = strum.alpha * 0.6;
					}
					else
					{
						daNote.alpha = strum.alpha;
					}
				}

                if (daNote.isSustainNote)
                	daNote.alpha = Math.min(daNote.alpha, 0.6);

                #if sys
                system.python.PythonScript.applyNoteModifiers(daNote,strum,Conductor.songPosition);
                #end
                if (modifierManager.used) {
                    var headTime=daNote.isSustainNote && daNote.sustainParent!=null ? daNote.sustainParent.strumTime : daNote.strumTime;
                    var headRemaining=headTime-Conductor.songPosition;
                    daNote.x+=modLane.pathX(headRemaining);
                    daNote.modifierScale=modLane.noteScale(headRemaining);
                    daNote.modifierAngle=daNote.isSustainNote?0:modLane.noteAngle(headRemaining);
                    daNote.modifierAlpha=modLane.noteAlpha(headRemaining);
                }


				if (!daNote.mustPress && daNote.wasGoodHit && !daNote.ignoreNote)
				{
					if (SONG.song != 'Tutorial')
						camZooming = true;

					var altAnim:String = "";

					if (SONG.notes[sectionForStep()] != null)
					{
						if (SONG.notes[sectionForStep()].altAnim)
							altAnim = '-alt';
					}

                    var customAnim = dispatchNoteBehavior(daNote, "opponentHit");
                    if (playOpponentCanAction(daNote)) customAnim = true;
					if (!customAnim && dad.canAutoAnim)
					{
					    switch (Math.abs(daNote.noteData))
					    {
					    	case 0:
					    		dad.playAnim('singLEFT' + altAnim, true);
					    	case 1:
					    		dad.playAnim('singDOWN' + altAnim, true);
					    	case 2:
					    		dad.playAnim('singUP' + altAnim, true);
					    	case 3:
					    		dad.playAnim('singRIGHT' + altAnim, true);
					    }
				    }

					dadStrums.forEach(function(spr:FlxSprite)
					{
						if (Math.abs(daNote.noteData) == spr.ID)
						{
							spr.animation.play('confirm', true);
						}
						if (spr.animation.curAnim.name == 'confirm' && !curStage.startsWith('school'))
						{
							spr.centerOffsets();
							spr.offset.x -= 13;
							spr.offset.y -= 13;
						}
						else
							spr.centerOffsets();
					});


					#if sys
					callOnScripts("dadNoteHit", [daNote]);
					#end

					dad.holdTimer = 0;

					if (SONG.needsVoices)
						vocals.volume = 1;

					daNote.kill();
					notes.remove(daNote, true);
                    daNote.destroy();
                    return;
                }

				var doKill:Bool = daNote.y < -daNote.height;
				if(Config.downScroll) doKill = daNote.y > FlxG.height;
                // Reverse/offset/boost must never judge or delete a future note based on Y.
                if (modifierManager.used) doKill=Conductor.songPosition-daNote.strumTime>Math.max(Conductor.safeZoneOffset+10,600);

				if (doKill)
				{
					if (daNote.mustPress && !daNote.wasGoodHit && !daNote.ignoreNote && !endingSong && !Config.botplay)
					{
						noteMiss(daNote);
					}

					daNote.active = false;
					daNote.visible = false;

					daNote.kill();
					notes.remove(daNote, true);
					daNote.destroy();
				}
			});
            // Process real hits first, then consider idle. Future notes no longer
            // reset the timer and an autoplay hold stays active through its tail.
            if (Config.botplay && !inCutscene)
                updatePlayerIdle(Conductor.songPosition < playerHoldEndMs);
	    }

		if (Config.botplay) {
			playerStrums.forEach(function(spr:FlxSprite)
		    {
			    if (spr.animation.finished)
			    {
				    spr.animation.play('static');
				    spr.centerOffsets();
			    }
		    });
		}

		dadStrums.forEach(function(spr:FlxSprite)
		{
			if (spr.animation.finished)
			{
				spr.animation.play('static');
				spr.centerOffsets();
			}
		});

		if (Config.botplay) {
			botplayTxt.scale.set(FlxMath.lerp(botplayTxt.scale.x, 1, 0.2), FlxMath.lerp(botplayTxt.scale.y, 1, 0.2));
		}

		#if debug
		if (FlxG.keys.justPressed.ONE)
			endSong();
		#end

        if (noteSkin != null && strumLineNotes != null)
            strumLineNotes.forEach(function(spr:FlxSprite) StrumVisuals.align(spr, curStage, noteSkin));
        if (generatedMusic && !paused) updateCameraMotion(elapsed);

		#if sys
		callOnScripts("updatePost", [elapsed]);
		#end
        applyCameraCinematics();
	}

    function applyCameraCinematics():Void {
        if (!cinematicCamera.used || startingSong || inCutscene || runVideo || endingSong || health <= 0) return;
        // No camera layer is touched by charts without the new events.
        cinematicOverlay.apply(cinematicCamera.sample(Conductor.songPosition),camFollowPos,camGame,camHUD);
    }

	function performEvent(event:ChartEvent, restoring:Bool = false, notifyScripts:Bool = true) {
        if (event == null || event.event == null) return;
        var kind = game.NoteSkin.isChangeEvent(event.event) ? "change noteskin" : StringTools.trim(event.event).toLowerCase();
        if (restoring && (kind == "screen shake" || kind == "flash")) {
            rememberSeekCameraEffect(event);
        } else if (CameraCinematics.handles(kind)) {
            var time = Math.max(0,event.strumtime);
            // Beat durations follow the existing EventDuration convention.
            // With tempo automation, sample the BPM at the cue timestamp.
            var beatMs = Conductor.crochet;
            if (Conductor.tempoMap != null) beatMs = 60000.0 / Conductor.tempoMap.bpmAt(time);
            if (!cinematicCamera.event(kind,event.variable1,event.variable2,time,beatMs))
                Logger.warn("Invalid camera event: " + kind + " / " + event.variable1 + " / " + event.variable2);
        } else {
            switch (kind) {
            case "set modifier", "tween modifier":
                // value;side;lane;duration;ease (duration may use beat suffix, e.g. 2b)
                var args=event.variable2==null?[]:event.variable2.split(";");
                var value=args.length>0?Std.parseFloat(args[0]):Math.NaN;
                var side=args.length>1?StringTools.trim(args[1]).toLowerCase():"player";
                var lane:Int=-1;
                var valid=true;
                if (args.length>2 && StringTools.trim(args[2])!="" && StringTools.trim(args[2])!="all") {
                    var parsed=Std.parseInt(StringTools.trim(args[2]));
                    if (parsed==null) valid=false; else lane=parsed;
                }
                var duration=kind=="tween modifier" && args.length>3?EventDuration.seconds(args[3],Conductor.crochet):0;
                var ease=args.length>4?StringTools.trim(args[4]):"linear";
                if (!valid || !modifierManager.tween(event.variable1,value,duration,ease,side,lane,event.strumtime))
                    Logger.warn("Invalid modifier event: "+event.variable1+" / "+event.variable2);
            case "clear modifiers":
                var side=event.variable1==null || StringTools.trim(event.variable1)==""?"both":StringTools.trim(event.variable1).toLowerCase();
                if (!modifierManager.clear(side,-1,event.variable2)) Logger.warn("Invalid clear modifiers event");
			case "bpm change":
				var newBPM = Std.parseFloat(event.variable1);
				if (Conductor.tempoMap == null && Math.isFinite(newBPM) && newBPM > 0) {
					Conductor.changeBPM(newBPM);
				}
			case "play animation":
				var animName = event.variable1;
				var target = event.variable2;
				if (animName != null && target != null) {
					switch (target.toLowerCase()) {
						case "bf": if (boyfriend != null) boyfriend.playAnim(animName, true);
						case "dad": if (dad != null) dad.playAnim(animName, true);
						case "gf": if (gf != null) gf.playAnim(animName, true);
					}
				}
            case "camera follow pos":
                if ((event.variable1 == null || StringTools.trim(event.variable1) == "")
                    && (event.variable2 == null || StringTools.trim(event.variable2) == "")) {
                    setCameraFocus("auto");
                } else {
                    var x = event.variable1 == null ? Math.NaN : Std.parseFloat(event.variable1);
                    var y = event.variable2 == null ? Math.NaN : Std.parseFloat(event.variable2);
                    if (Math.isFinite(x) && Math.isFinite(y)) setCameraPosition(x, y, restoring);
                }
            case "camera focus":
                setCameraFocus(event.variable1);

			case "change noteskin":
                var id = game.NoteSkin.eventSkinId(event);
                Logger.info("Change Noteskin event: '" + id + "' at " + Std.int(event.strumtime) + " ms");
                changeNoteSkin(id);
			case "change character":
				var target = event.variable1;
				var charName = event.variable2;
				if (target != null && charName != null) {
					switch (target.toLowerCase()) {
						case "bf": changeCharacter(charName, 0);
						case "dad": changeCharacter(charName, 1);
						case "gf": changeCharacter(charName, 2);
					}
				}
            case "rain intensity":
                var intensity = event.variable1 == null ? Math.NaN : Std.parseFloat(event.variable1);
                setRainIntensity(intensity, EventDuration.seconds(event.variable2, Conductor.crochet));
            case "rain speed":
                var speed = event.variable1 == null ? Math.NaN : Std.parseFloat(event.variable1);
                var args = event.variable2 == null ? [""] : event.variable2.split(";");
                var ease = args.length > 1 ? rainEventEase(args[1]) : FlxEase.quadInOut;
                setRainSpeed(speed, EventDuration.seconds(args[0], Conductor.crochet), ease);
            case "set dance frequency":
                var target = event.variable1 == null ? "" : StringTools.trim(event.variable1).toLowerCase();
                var frequency = event.variable2 == null ? null : Std.parseInt(event.variable2);
                var character:Character = switch (target) {
                    case "bf": boyfriend;
                    case "dad": dad;
                    case "gf": gf;
                    default: null;
                };
                if (character != null && frequency != null && frequency >= 0) {
                    character.skipDance = frequency == 0;
                    if (frequency > 0) character.danceEveryNumBeats = frequency;
                }
            case "lightning enabled":
                var value = event.variable1 == null ? "" : StringTools.trim(event.variable1).toLowerCase();
                if (value == "true" || value == "on" || value == "1") setLightningEnabled(true);
                else if (value == "false" || value == "off" || value == "0") setLightningEnabled(false);
            case "lightning strike":
                if (!restoring) triggerLightning();
			case "screen shake":
				var intensity = Std.parseFloat(event.variable1);
				var duration = Std.parseFloat(event.variable2);
				if (!Math.isNaN(intensity) && !Math.isNaN(duration)) {
					camGame.shake(intensity, duration);
				}
			case "flash":
				var duration = Std.parseFloat(event.variable1);
				if (!Math.isNaN(duration)) {
					var color:FlxColor = FlxColor.WHITE;
					if (event.variable2 != null) {
						var parsedColor = FlxColor.fromString(event.variable2);
						if (parsedColor != null) {
							color = parsedColor;
						}
					}
					camGame.flash(color, duration);
				}
            case "add camera zoom":
                var zoomGame = Std.parseFloat(event.variable1);
                var zoomHUD = Std.parseFloat(event.variable2);
                if (!Math.isNaN(zoomGame)) {
                    FlxG.camera.zoom += zoomGame;
                }
                if (!Math.isNaN(zoomHUD)) {
                    camHUD.zoom += zoomHUD;
                }
			case "tween hud alpha":
				var alpha = Std.parseFloat(event.variable1);
				var duration = Std.parseFloat(event.variable2);
				if (!Math.isNaN(alpha) && !Math.isNaN(duration)) {
					FlxTween.tween(camHUD, {alpha: alpha}, duration);
				}
			case "set hud alpha":
				var alpha = Std.parseFloat(event.variable1);
				if (!Math.isNaN(alpha)) {
					camHUD.alpha = alpha;
				}
		    }
        }
		#if sys
        // Custom JSON events (including unknown event names) use the very
        // same HScript entry point during playback and reconstruction.
		if (notifyScripts) callOnScripts("performEvent", [event]);
		#end
	}

    public function resume() {
		if (curStage == "phillyBlazin" && unpauseSoundCheck){
			unpauseSoundCheck = false;
			lightningSound.play(false);
		}

		#if sys
		callOnScripts("resume", []);
		#end
	}

    /** Return control to the chart, or follow a chosen character until changed. */
    public function setCameraFocus(target:String):Void {
        if (target == null) return;
        var mode = StringTools.trim(target).toLowerCase();
        if (mode == "both") mode = "center";
        if (mode != "auto" && mode != "bf" && mode != "dad" && mode != "gf" && mode != "center") return;
        if (mode != cameraFocusMode || isCameraOnForcedPos) {
            cameraFocusedCharacter = null;
            cameraCenterReady = false;
        }
        cameraFocusMode = mode;
        isCameraOnForcedPos = false;
        cameraManualPosition = false;
    }

    /** Lock the target without editing the camera scroll directly. */
    public function setCameraPosition(x:Float, y:Float, snap:Bool = false):Void {
        if (camFollow == null || camFollowPos == null || !Math.isFinite(x) || !Math.isFinite(y)) return;
        isCameraOnForcedPos = true;
        cameraFocusedCharacter = null;
        cameraCenterReady = false;
        cameraManualPosition = false;
        camFollow.set(x, y);
        if (snap) camFollowPos.setPosition(x, y);
        rememberCameraPosition();
    }

    /** Track the actual focus rather than comparing one coordinate to a hardcoded offset.
        Leave script-authored camFollow offsets intact as the same character moves. */
    function updateCameraAnchor():Void {
        if (inCutscene || isCameraOnForcedPos) {
            cameraFocusedCharacter = null;
            cameraCenterReady = false;
            return;
        }
        if (cameraFocusMode == "center" && boyfriend != null && dad != null) {
            // Frame both performers without firing a fake bfTurn / dadTurn.
            var middleX = (boyfriend.x + boyfriend.width*0.5 + dad.x + dad.width*0.5)*0.5;
            var middleY = (boyfriend.y + boyfriend.height*0.5 + dad.y + dad.height*0.5)*0.5 - 80;
            if (!cameraCenterReady) camFollow.set(middleX,middleY);
            else camFollow.set(camFollow.x+middleX-cameraAnchorX,camFollow.y+middleY-cameraAnchorY);
            cameraAnchorX = middleX;
            cameraAnchorY = middleY;
            cameraCenterReady = true;
            cameraFocusedCharacter = null;
            return;
        }
        cameraCenterReady = false;
        var focus:Character = null;
        var isPlayerFocus:Bool = false;
        switch (cameraFocusMode) {
            case "bf": focus = boyfriend; isPlayerFocus = true;
            case "dad": focus = dad;
            case "gf": focus = gf;
            default:
                var index = Std.int(Math.max(0, sectionForStep()));
                var section = SONG.notes[index];
                if (section == null) return;
                isPlayerFocus = section.mustHitSection;
                focus = isPlayerFocus ? boyfriend : dad;
        }
        if (focus == null) return;
        var midX = focus.x + focus.width * 0.5;
        var midY = focus.y + focus.height * 0.5;
        var x = midX + (isPlayerFocus ? -100 : focus == gf ? 0 : 150);
        var y = midY + (focus == gf ? 0 : -100);
        // Keep the existing stage-specific framing.
        if (isPlayerFocus) {
            switch (curStage) {
                case "limo": x = midX - 300;
                case "mall": y = midY - 200;
                case "school", "schoolEvil": x = midX - 300; y = midY - 250;
                case "phillyBlazin": // camera_boyfriend: [0, 0]
            }
        } else if (focus == dad) {
            switch (dad.curCharacter) {
                case "mom": y = midY;
                case "senpai", "senpai-angry": x = midX - 100; y = midY - 430;
            }
            if (curStage == "phillyBlazin") { // camera_opponent: [50, -455]
                x += 50;
                y -= 455;
            }
        }
        if (focus.cameraOffset != null && focus.cameraOffset.length >= 2) {
            x += focus.cameraOffset[0];
            y += focus.cameraOffset[1];
        }
        var changed = focus != cameraFocusedCharacter;
        if (changed) camFollow.set(x, y);
        else if (x != cameraAnchorX || y != cameraAnchorY)
            camFollow.set(camFollow.x + x - cameraAnchorX, camFollow.y + y - cameraAnchorY);
        cameraAnchorX = x;
        cameraAnchorY = y;
        cameraFocusedCharacter = focus;
        if (!changed) return;

        if (focus == dad || isPlayerFocus) {
            if (abot != null && abotLookDir != isPlayerFocus) {
                abotLookDir = isPlayerFocus;
                if (isPlayerFocus) abot.lookRight(); else abot.lookLeft();
            }
            if (focus == dad && dad.curCharacter == "mom" && vocals != null) vocals.volume = 1;
            if (SONG.song.toLowerCase() == "tutorial") {
                if (isPlayerFocus) FlxTween.tween(camGame, {zoom: 1}, Conductor.stepCrochet * 4 / 1000, {ease: FlxEase.elasticInOut});
                else tweenCamIn();
            }
            #if sys
            callOnScripts(isPlayerFocus ? "bfTurn" : "dadTurn", []);
            #end
        }
    }

    function rememberCameraPosition():Void {
        if (camFollow == null || camFollowPos == null) return;
        cameraLastX = camFollowPos.x;
        cameraLastY = camFollowPos.y;
        cameraLastTargetX = camFollow.x;
        cameraLastTargetY = camFollow.y;
        cameraSnapshotReady = true;
    }

    function updateCameraMotion(elapsed:Float):Void {
        if (camFollow == null || camFollowPos == null) return;
        if (inCutscene) {
            cameraFocusedCharacter = null;
            cameraCenterReady = false;
            rememberCameraPosition();
            return;
        }
        var positionChanged = cameraSnapshotReady && (camFollowPos.x != cameraLastX || camFollowPos.y != cameraLastY);
        var targetChanged = cameraSnapshotReady && (camFollow.x != cameraLastTargetX || camFollow.y != cameraLastTargetY);
        if (isCameraOnForcedPos) {
            // A script can directly set/tween camFollowPos, or supply a smooth
            // target through camFollow. Don't overwrite a manual camera position.
            if (positionChanged) cameraManualPosition = true;
            else if (targetChanged) cameraManualPosition = false;
        } else {
            cameraManualPosition = false;
        }
        if (!cameraManualPosition) {
            var weight = CameraMotion.weight(elapsed, 2.4 * cameraSpeed);
            camFollowPos.setPosition(FlxMath.lerp(camFollowPos.x, camFollow.x, weight),
                FlxMath.lerp(camFollowPos.y, camFollow.y, weight));
        }
        rememberCameraPosition();
    }

    function updateCameraZoom(elapsed:Float):Void {
        if (!camZooming) return;
        var weight = CameraMotion.weight(elapsed, -Math.log(0.95) * 60 * cameraZoomSpeed);
        camGame.zoom = FlxMath.lerp(camGame.zoom, defaultCamZoom, weight);
        camHUD.zoom = FlxMath.lerp(camHUD.zoom, 1, weight);
    }

	function snapCamFollowToPos(x:Float, y:Float) {
		camFollow.set(x, y);
		camFollowPos.setPosition(x, y);
        rememberCameraPosition();
	}

	function endSong():Void
	{
        if (isChartSeeking || endingSong || destroyingPlayState || runVideo) return;
        cinematicOverlay.remove();
        endingSong = true;
        Logger.info("Song finished: " + SONG.song + " | score=" + songScore + " | misses=" + songMisses
            + (chartTestMode ? " | chart test" : ""));
		canPause = false;
		deathCounter = 0;
        if (FlxG.sound.music != null) {
            FlxG.sound.music.onComplete = null;
            FlxG.sound.music.volume = 0;
            FlxG.sound.music.stop();
        }
        if (vocals != null) {
            vocals.volume = 0;
            vocals.stop();
        }
        lightningActive = false;
        if (lightningSound != null) lightningSound.stop();
        seenCutscene = false;
        inCutscene = false;

        // A chart test is not a scored playthrough or a story progression.
        if (chartTestMode) {
            returnToChartEditor();
            return;
        }
		if (SONG.validScore && !startedInChartEditor)
		{
			#if !switch
			Highscore.saveScore(SONG.song, songScore, storyDifficultyText);
			#end
		}

		#if sys
        callOnScripts('endSong', []);
        #end
        // The script may supply its own outro; it always wins over defaults.
        if (runVideo) return;
        var allowDefaultRoute = isStoryMode
            ? (storyPlaylist.length <= 1 ? goToStory : goToGame) : goToFreeplay;
        if (playEndVideo && storyCutscenesEnabled() && allowDefaultRoute) {
            var outro = switch (SONG.song.toLowerCase()) {
                case "2hot": "2hotCutscene";
                case "blazin": "blazinCutscene";
                default: null;
            };
            if (outro != null && requestVideo(outro, completeSong)) return;
        }
        completeSong();
    }

    function completeSong():Void {
        if (songCompletionDispatched || destroyingPlayState) return;
        songCompletionDispatched = true;
        inCutscene = false;
        // Keep the black cover during the outgoing route. If a custom script
        // owns the destination, restore the scene rather than trapping it.
        var automaticRoute = isStoryMode
            ? (storyPlaylist.length <= 1 ? goToStory : goToGame) : goToFreeplay;
        if (!automaticRoute && black != null) {
            removeVideoCover();
            camHUD.visible = videoHUDVisible;
        }

		if (isStoryMode)
		{
			campaignScore += songScore;

			storyPlaylist.remove(storyPlaylist[0]);

			if (storyPlaylist.length <= 0)
			{
				if (goToStory)
				    FlxG.sound.playMusic(TitleState.freakyMenu);

				transIn = FlxTransitionableState.defaultTransIn;
				transOut = FlxTransitionableState.defaultTransOut;

				if (goToStory)
				    FlxG.switchState(new StoryMenuState());

				if (SONG.validScore)
				{
					Highscore.saveWeekScore(storyWeek, campaignScore, storyDifficultyText);
				}

				FlxG.save.flush();
			}
			else
			{
				var difficulty:String = "";

				if (storyDifficultyText.toLowerCase() != "normal")
					difficulty += '-${storyDifficultyText.toLowerCase()}';

				Logger.info("Loading next story chart: " + PlayState.storyPlaylist[0].toLowerCase() + difficulty);

				if (SONG.song.toLowerCase() == 'eggnog')
				{
					var blackShit:FlxSprite = new FlxSprite(-FlxG.width * FlxG.camera.zoom,
						-FlxG.height * FlxG.camera.zoom).makeGraphic(FlxG.width * 3, FlxG.height * 3, FlxColor.BLACK);
					blackShit.scrollFactor.set();
					add(blackShit);
					camHUD.visible = false;

					FlxG.sound.play(Paths.sound('Lights_Shut_off'));
				}

				prevCamFollow = camFollow;
				prevCamFollowPos = camFollowPos;

				PlayState.SONG = Song.loadFromJson(PlayState.storyPlaylist[0].toLowerCase() + difficulty, PlayState.storyPlaylist[0]);
				FlxG.sound.music.stop();

				if (goToGame) {
					leavingForSong = true;
					LoadingState.loadAndSwitchState(new PlayState());
				}
			}
		}
		else
		{
			Logger.info("Returning to Freeplay after song completion");
			if (goToFreeplay)
			    FlxG.switchState(new FreeplayState());
		}
	}

	/** Preload a character before gameplay: 0 = player, 1 = opponent, 2 = GF. */
	public function addCharacterToList(newCharacter:String, type:Int) {
		var cPosX:Float;
		var cPosY:Float;

		switch(type) {
			case 0:
				if(!boyfriendMap.exists(newCharacter)) {
					cPosX = boyfriend.x - boyfriend.characterOffset[0];
					cPosY = boyfriend.y - boyfriend.characterOffset[1];
					var newBoyfriend:Boyfriend = new Boyfriend(cPosX, cPosY, newCharacter);
                    newBoyfriend.cameras = [camGame];
					boyfriendMap.set(newCharacter, newBoyfriend);
					boyfriendGroup.add(newBoyfriend);
					newBoyfriend.alpha = 0;
					newBoyfriend.active = false;
					newBoyfriend.x += newBoyfriend.characterOffset[0];
					newBoyfriend.y += newBoyfriend.characterOffset[1];
				}

			case 1:
				if(!dadMap.exists(newCharacter)) {
					cPosX = dad.x - dad.characterOffset[0];
					cPosY = dad.y - dad.characterOffset[1];
					var newDad:Character = new Character(cPosX, cPosY, newCharacter);
                    newDad.cameras = [camGame];
					dadMap.set(newCharacter, newDad);
					dadGroup.add(newDad);
					newDad.alpha = 0;
					newDad.active = false;
					newDad.x += newDad.characterOffset[0];
					newDad.y += newDad.characterOffset[1];
				}

			case 2:
				if(!gfMap.exists(newCharacter)) {
					var newGf:Character = new Character(gf.x, gf.y, newCharacter, false);
                    newGf.cameras = [camGame];
					newGf.scrollFactor.set(0.95, 0.95);
					gfMap.set(newCharacter, newGf);
					gfGroup.add(newGf);
					newGf.alpha = 0;
					newGf.active = false;
				}
		}
	}

	public function changeCharacter(charName:String, charType:Int, ?delBef:Bool = false)
	{
		if (charType < 0)
			charType = 0;

		if (charType > 2)
			charType = 2;
		
		switch(charType) {
			case 0:
				if(boyfriend.curCharacter != charName) {
					if(!boyfriendMap.exists(charName)) {
						addCharacterToList(charName, charType);
					}
					var lastAlpha:Float = boyfriend.alpha;
					boyfriend.alpha = 0;
					boyfriend.active = false;
					boyfriend = boyfriendMap.get(charName);
					boyfriend.alpha = lastAlpha;
					boyfriend.active = true;
					iconP1.changeIcon(boyfriend.healthIcon);
				}
			case 1:
				if(dad.curCharacter != charName) {
					if(!dadMap.exists(charName)) {
						addCharacterToList(charName, charType);
					}
					var lastAlpha:Float = dad.alpha;
					dad.alpha = 0;
					dad.active = false;
					dad = dadMap.get(charName);
					dad.alpha = lastAlpha;
					dad.active = true;
					iconP2.changeIcon(dad.healthIcon);
				}
			case 2:
				if(gf.curCharacter != charName) {
					if(!gfMap.exists(charName)) {
						addCharacterToList(charName, charType);
					}
					var lastAlpha:Float = gf.alpha;
					gf.alpha = 0;
					gf.active = false;
					var lastColor = gf.color;
					gf = gfMap.get(charName);
                    if (curStage == "phillyBlazin" && abot != null && abot.lightingSource != null) {
                        gf.color = lastColor;
                        abot.lightingSource = gf;
                    }
					gf.alpha = lastAlpha;
					gf.active = true;
				}
		}
	}

	public function removeCharacterFromList(charName:String, charType:Int)
	{
		if (charType < 0)
			charType = 0;

		if (charType > 2)
			charType = 2;

		var chId:Character;
		var bfId:Boyfriend;

		switch (charType)
		{
			case 0:
				if(boyfriendMap.exists(charName)) {
					bfId = boyfriendMap.get(charName);
					// Never destroy a character that is still in use.
					if (bfId == boyfriend) return;
					boyfriendMap.remove(charName);
					boyfriendGroup.remove(bfId, true);
					bfId.destroy();
				}
			case 1:
				if(dadMap.exists(charName)) {
					chId = dadMap.get(charName);
					// Never destroy a character that is still in use.
					if (chId == dad) return;
					dadMap.remove(charName);
					dadGroup.remove(chId, true);
					chId.destroy();
				}
			case 2:
				if(gfMap.exists(charName)) {
					chId = gfMap.get(charName);
					// Never destroy a character that is still in use.
					if (chId == gf) return;
					gfMap.remove(charName);
					gfGroup.remove(chId, true);
					chId.destroy();
				}
		}
	}

	var endingSong:Bool = false;

	private function popUpScore(strumtime:Float, note:Note):Void
	{
		var noteDiff:Float = Math.abs(strumtime - Conductor.songPosition);
		// boyfriend.playAnim('hey');
		vocals.volume = 1;

		var placement:String = Std.string(combo);

		var coolText:FlxText = new FlxText(0, 0, 0, placement, 32);
		coolText.screenCenter();
		coolText.x = FlxG.width * 0.55;
		//

		var rating:FlxSprite = new FlxSprite();
		var score:Int = 350;

		var daRating:String = "sick";

		if (noteDiff > Conductor.safeZoneOffset * 0.9)
		{
			daRating = 'shit';
			score = 50;
		}
		else if (noteDiff > Conductor.safeZoneOffset * 0.75)
		{
			daRating = 'bad';
			score = 100;
		}
		else if (noteDiff > Conductor.safeZoneOffset * 0.2)
		{
			daRating = 'good';
			score = 200;
		}

		if (daRating == 'sick' && Config.noteSplashes) {
			createNoteSplash(note.noteData);
		}

		#if sys
		setOnScripts("daRating", daRating);
        callOnScripts("popUpScore", [strumtime, note]);
		#end

		songScore += score;

		/* if (combo > 60)
				daRating = 'sick';
			else if (combo > 12)
				daRating = 'good'
			else if (combo > 4)
				daRating = 'bad';
		 */

		var pixelShitPart1:String = "";
		var pixelShitPart2:String = '';

		if (curStage.startsWith('school'))
		{
			pixelShitPart1 = 'weeb/pixelUI/';
			pixelShitPart2 = '-pixel';
		}

		rating.loadGraphic(Paths.image(pixelShitPart1 + daRating + pixelShitPart2));
		rating.screenCenter();
		rating.x = coolText.x - 40;
		rating.y -= 60;
		rating.acceleration.y = 550;
		rating.velocity.y -= FlxG.random.int(140, 175);
		rating.velocity.x -= FlxG.random.int(0, 10);

		var comboSpr:FlxSprite = new FlxSprite().loadGraphic(Paths.image(pixelShitPart1 + 'combo' + pixelShitPart2));
		comboSpr.screenCenter();
		comboSpr.x = coolText.x;
		comboSpr.acceleration.y = 600;
		comboSpr.velocity.y -= 150;

		comboSpr.velocity.x += FlxG.random.int(1, 10);
		add(rating);

		if (!curStage.startsWith('school'))
		{
			rating.setGraphicSize(Std.int(rating.width * 0.7));
			rating.antialiasing = true;
			comboSpr.setGraphicSize(Std.int(comboSpr.width * 0.7));
			comboSpr.antialiasing = true;
		}
		else
		{
			rating.setGraphicSize(Std.int(rating.width * daPixelZoom * 0.7));
			comboSpr.setGraphicSize(Std.int(comboSpr.width * daPixelZoom * 0.7));
		}

		comboSpr.updateHitbox();
		rating.updateHitbox();

		var seperatedScore:Array<Int> = [];

		seperatedScore.push(Math.floor(combo / 100));
		seperatedScore.push(Math.floor((combo - (seperatedScore[0] * 100)) / 10));
		seperatedScore.push(combo % 10);

		var daLoop:Int = 0;
		for (i in seperatedScore)
		{
			var numScore:FlxSprite = new FlxSprite().loadGraphic(Paths.image(pixelShitPart1 + 'num' + Std.int(i) + pixelShitPart2));

			numScore.screenCenter();
			numScore.x = coolText.x + (43 * daLoop) - 90;
			numScore.y += 80;

			if (!curStage.startsWith('school'))
			{
				numScore.antialiasing = true;
				numScore.setGraphicSize(Std.int(numScore.width * 0.5));
			}
			else
			{
				numScore.setGraphicSize(Std.int(numScore.width * daPixelZoom));
			}
			numScore.updateHitbox();

			numScore.acceleration.y = FlxG.random.int(200, 300);
			numScore.velocity.y -= FlxG.random.int(140, 160);
			numScore.velocity.x = FlxG.random.float(-5, 5);

			if (combo >= 10 || combo == 0)
				add(numScore);

			FlxTween.tween(numScore, {alpha: 0}, 0.2, {
				onComplete: function(tween:FlxTween)
				{
					numScore.destroy();
				},
				startDelay: Conductor.crochet * 0.002
			});

			daLoop++;
		}
		/* 
			Logger.log(combo);
			Logger.log(seperatedScore);
		 */

		coolText.text = Std.string(seperatedScore);
		// add(coolText);

		FlxTween.tween(rating, {alpha: 0}, 0.2, {
			startDelay: Conductor.crochet * 0.001
		});

		FlxTween.tween(comboSpr, {alpha: 0}, 0.2, {
			onComplete: function(tween:FlxTween)
			{
				coolText.destroy();
				comboSpr.destroy();

				rating.destroy();
			},
			startDelay: Conductor.crochet * 0.001
		});

		if (automationTimeline == null) curSection += 1;
	}

	private function createNoteSplash(note:Int){
		var effect=modifierManager.lane(true,note);
        bigSplashy = new NoteSplash(playerStrums.members[note].x+effect.x, playerStrums.members[note].y+effect.y, note);
		bigSplashy.cameras = [camHUD];
		add(bigSplashy);

		#if sys
		callOnScripts('createNoteSplash', [note]);
		#end
	}

    function updatePlayerIdle(holding:Bool):Void {
        if (boyfriend == null || boyfriend.animation.curAnim == null || boyfriend.stunned
            || !boyfriend.canAutoAnim || boyfriend.skipDance || boyfriend.debugMode) return;
        if (SingAnimationTiming.canReturnToIdle(boyfriend.animation.curAnim.name, boyfriend.holdTimer,
                Conductor.stepCrochet, boyfriend.singDuration, holding)) {
            boyfriend.dance();
            boyfriend.holdTimer = 0;
        }
    }

    function playPlayerNoteAnim(name:String, sustain:Bool):Void {
        var current = boyfriend.animation.curAnim;
        if (SingAnimationTiming.shouldRestart(current == null ? null : current.name, name, sustain))
            boyfriend.playAnim(name, true);
    }

	public function keyShit():Void {
		var holdingArray:Array<Bool> = [controls.LEFT, controls.DOWN, controls.UP, controls.RIGHT];
		var controlArray:Array<Bool> = [controls.LEFT_P, controls.DOWN_P, controls.UP_P, controls.RIGHT_P];
        var matchedLanes:Array<Int> = [];

		if (holdingArray.contains(true) && generatedMusic) {
			notes.forEachAlive(function(daNote:Note) {
                var lane = daNote.noteData;
                if (daNote.isSustainNote && daNote.canBeHit && daNote.mustPress
                    && !daNote.tooLate && !daNote.wasGoodHit && lane >= 0 && lane < 4 && holdingArray[lane]) {
                    // A fresh press can legitimately hit a sustain before the
                    // tap-candidate scan. Don't charge it as an extra press.
                    if (controlArray[lane] && !matchedLanes.contains(lane)) matchedLanes.push(lane);
                    goodNoteHit(daNote);
                }
			});
		}

		if (controlArray.contains(true) && generatedMusic) {
			boyfriend.holdTimer = 0;

			var possibleNotes:Array<Note> = [];
			var ignoreList:Array<Int> = [];
			var removeList:Array<Note> = [];

			notes.forEachAlive(function(daNote:Note) {
				if (daNote.canBeHit && daNote.mustPress && !daNote.tooLate && !daNote.wasGoodHit
                    && daNote.noteData >= 0 && daNote.noteData < 4) {
					if (ignoreList.contains(daNote.noteData)) {
						for (possibleNote in possibleNotes) {
							if (possibleNote.noteData == daNote.noteData && Math.abs(daNote.strumTime - possibleNote.strumTime) < 10) {
								removeList.push(daNote);
							} else if (possibleNote.noteData == daNote.noteData && daNote.strumTime < possibleNote.strumTime) {
								possibleNotes.remove(possibleNote);
								possibleNotes.push(daNote);
							}
						}
					} else {
						possibleNotes.push(daNote);
						ignoreList.push(daNote.noteData);
					}
				}
			});

			for (badNote in removeList) {
				badNote.kill();
				notes.remove(badNote, true);
				badNote.destroy();
			}

			possibleNotes.sort(function(note1:Note, note2:Note) {
				return Std.int(note1.strumTime - note2.strumTime);
			});

			if (perfectMode) {
                if (possibleNotes.length > 0) goodNoteHit(possibleNotes[0]);
            } else {
                // A miss press belongs to the KEY, not an arbitrary chart note.
                // Evaluate each pressed lane exactly once, even with no notes.
                for (lane in ignoreList)
                    if (!matchedLanes.contains(lane)) matchedLanes.push(lane);
                for (lane in GhostTapInput.unmatched(controlArray, matchedLanes, Config.ghostTapping))
                    noteMissPress(lane);

                // Keep correct presses independent of any extra keys in a chord.
                // Apply the original hit logic after miss presses.
                for (possibleNote in possibleNotes) {
                    if (controlArray[possibleNote.noteData]) goodNoteHit(possibleNote);
                }
            }
		}

        updatePlayerIdle(holdingArray.contains(true));

		playerStrums.forEach(function(spr:FlxSprite) {
			if (controlArray[spr.ID] && spr.animation.curAnim.name != 'confirm')
				spr.animation.play('pressed');
			if (!holdingArray[spr.ID])
				spr.animation.play('static');

			if (!curStage.startsWith('school')) {
				spr.centerOrigin();

				spr.offset.x = spr.frameWidth / 2;
				spr.offset.y = spr.frameHeight / 2;

				spr.offset.x -= 156 * spr.scale.x / 2;
				spr.offset.y -= 156 * spr.scale.y / 2;
			} else
				spr.centerOffsets();
		});
	}

	public var resetMissHealth = false;

	function noteMiss(note:Note):Void
	{
		if (!boyfriend.stunned && !Config.botplay && !note.ignoreNote)
		{
            note.missed = true;
            applyMissPenalty();

            if (note.noteType == "weekend-1-firegun") {
                resetMissHealth = true;

				boyfriend.playAnim('shootMISS', true);
				FlxG.sound.play(Paths.sound("Pico_Bonk", "weekend1"));
				canHit();

				FlxTween.tween(this, {defaultCamZoom: 0.85}, (Conductor.crochet/1000) * 2, {
					ease: FlxEase.expoOut,
					onComplete: function(tween:FlxTween) {
                        defaultCamZoom = 0.75;
					}
				});

				// FlxTween.tween(camFollowPos, {
				// 	x: boyfriend.getMidpoint().x - 100 + boyfriend.cameraOffset[0],
				// 	y: boyfriend.getMidpoint().y - 100 + boyfriend.cameraOffset[1]
				// }, 1.9);

				health -= 0.5;
			}

			#if sys
			callOnScripts("noteMiss", [note]);
			#end

            playMissSound();

			boyfriend.stunned = true;

			// get stunned for 5 seconds
			new FlxTimer().start(5 / 60, function(tmr:FlxTimer)
			{
				boyfriend.stunned = false;
			});

            // If an older chart note expires in the same frame as a wrong
            // key press, don't replace the more immediate input animation.
            var customAnim = dispatchNoteBehavior(note, "miss");
            if (!customAnim && !missPressThisFrame) playMissAnimation(note.noteData);
		}
	}

    function applyMissPenalty():Void {
        if (!resetMissHealth) health -= 0.04;
        if (combo > 5 && gf != null && gf.animOffsets.exists("sad")) gf.playAnim("sad");
        combo = 0;
        songScore -= 10;
        songMisses++;
        totalPlayed++;
        if (vocals != null) vocals.volume = 0;
    }

    function playMissSound():Void {
        FlxG.sound.play(Paths.soundRandom("missnote", 1, 3), FlxG.random.float(0.1, 0.2));
    }

    function playMissAnimation(lane:Int):Void {
        if (boyfriend != null && boyfriend.isHoldingFinalPose()) return;
        var name = GhostTapInput.missAnimation(lane);
        if (name == null) return;
        boyfriend.holdTimer = 0;
        if (boyfriend.animation.getByName(name) != null) {
            boyfriend.playAnim(name, true);
        } else {
            // Some custom characters have no miss animation. Use their
            // matching sing direction, never a different lane's animation.
            var sing = name.substr(0, name.length - 4);
            if (boyfriend.animation.getByName(sing) != null) boyfriend.playAnim(sing, true);
        }
    }

    /** Extra key presses never have a Note or trigger chart-note effects. */
    public function noteMissPress(lane:Int):Void {
        if (lane < 0 || lane >= 4 || Config.ghostTapping || Config.botplay
            || startingSong || endingSong || paused || inCutscene
            || boyfriend == null) return;

        missPressThisFrame = true;
        applyMissPenalty();
        #if sys
        callOnScripts("noteMissPress", [lane]);
        #end
        playMissSound();
        // No stun timer for a stray press: fast consecutive key presses
        // still register their own direction and their own miss.
        playMissAnimation(lane);
    }

	/** Plays the player's Weekend 1 gun actions through Character.playAction().
	    Gun actions lock normal dancing until the action has finished. */
	function playPlayerGunAnimation(action:String):Bool
	{
		if (boyfriend == null || action == null) return false;

		// playAction handles action priority/locking; don't run the gun effects
		// if this character does not have the requested action available.
		if (!boyfriend.playAction(action)) return false;

		boyfriend.danceLockout = true;
		boyfriend.holdTimer = 0;

		switch (action)
		{
			case "cock":
				FlxG.sound.play(Paths.sound("Gun_Prep", "weekend1"));
				createCharacterGlow();
				createBullet();
			case "shoot":
				finishedShooting = false;
				Logger.log("SHOOT ACTION STARTED");

				var currentAnim = boyfriend.animation.curAnim;
				if (currentAnim != null && currentAnim.name == "shoot")
				{
					boyfriend.animation.finishCallback = function(name:String)
					{
						if (!finishedShooting)
						{
							Logger.log("SHOOT ACTION FINISHED");
							finishedShooting = true;
							boyfriend.danceLockout = false;
							boyfriend.dance();
						}
					};
				}

				FlxG.sound.play(Paths.soundRandom("shot", 1, 4, "weekend1"));
				stageDarken();
				canShot();

				FlxTween.tween(this, {defaultCamZoom: 0.85}, (Conductor.crochet / 1000) * 2, {
					ease: FlxEase.expoOut,
					onComplete: function(tween:FlxTween) {
						defaultCamZoom = 0.75;
					}
				});
			default:
				boyfriend.danceLockout = false;
				return false;
		}

		return true;
	}

	public var resetGoodNoteHitHealth = false;

	function goodNoteHit(note:Note):Void
	{
		if (!note.wasGoodHit)
		{
			#if sys
			callOnScripts("goodNoteHit", [note]);
			#end

            if (note.noteType == "weekend-1-cockgun") {
                playPlayerGunAnimation("cock");
            } else if (note.noteType == "weekend-1-firegun") {
                playPlayerGunAnimation("shoot");
            }

			if(note.ignoreNote) return;

            // A real tap or sustain hit renews the sing timer, not every nearby note.
            boyfriend.holdTimer = 0;
            playerHoldEndMs = SingAnimationTiming.extendHold(playerHoldEndMs, note.strumTime,
                note.sustainLength, note.isSustainNote);

			if (!note.isSustainNote)
			{
				popUpScore(note.strumTime, note);
				songHits++;
                totalPlayed++;
				combo += 1;
			}

			if (!resetGoodNoteHitHealth) {
			    if (note.noteData >= 0)
			    	health += 0.023;
			    else
			    	health += 0.004;
		    }

            var customAnim = dispatchNoteBehavior(note, "playerHit");
			if (!customAnim && boyfriend.canAutoAnim)
			{
			    switch (note.noteData)
			    {
			    	case 0:
			    		playPlayerNoteAnim('singLEFT', note.isSustainNote);
			    	case 1:
			    		playPlayerNoteAnim('singDOWN', note.isSustainNote);
			    	case 2:
			    		playPlayerNoteAnim('singUP', note.isSustainNote);
			    	case 3:
			    		playPlayerNoteAnim('singRIGHT', note.isSustainNote);
			    }
		    }

			playerStrums.forEach(function(spr:FlxSprite)
			{
				if (Math.abs(note.noteData) == spr.ID)
				{
				    spr.animation.play('confirm', true);
				}
			});

			note.wasGoodHit = true;
			vocals.volume = 1;

			if (!note.isSustainNote)
			{
				note.kill();
				notes.remove(note, true);
				note.destroy();
			}
		}
	}

	var fastCarCanDrive:Bool = true;

	function resetFastCar():Void
	{
		fastCar.x = -12600;
		fastCar.y = FlxG.random.int(140, 250);
		fastCar.velocity.x = 0;
		fastCarCanDrive = true;
	}

	function fastCarDrive()
	{
		FlxG.sound.play(Paths.soundRandom('carPass', 0, 1), 0.7);

		fastCar.velocity.x = (FlxG.random.int(170, 220) / FlxG.elapsed) * 3;
		fastCarCanDrive = false;
		new FlxTimer().start(2, function(tmr:FlxTimer)
		{
			resetFastCar();
		});
	}

	function moveTank():Void
	{
		if (!inCutscene)
		{
			var daAngleOffset:Float = 1;
			tankAngle += FlxG.elapsed * tankSpeed;
			tankGround.angle = tankAngle - 90 + 15;

			tankGround.x = tankX + Math.cos(FlxAngle.asRadians((tankAngle * daAngleOffset) + 180)) * 1500;
			tankGround.y = 1300 + Math.sin(FlxAngle.asRadians((tankAngle * daAngleOffset) + 180)) * 1100;
		}
	}

	var tankResetShit:Bool = false;
	var tankMoving:Bool = false;
	var tankAngle:Float = FlxG.random.int(-90, 45);
	var tankSpeed:Float = FlxG.random.float(5, 7);
	var tankX:Float = 400;

	var trainMoving:Bool = false;
	var trainFrameTiming:Float = 0;

	var trainCars:Int = 8;
	var trainFinishing:Bool = false;
	var trainCooldown:Int = 0;

	function trainStart():Void
	{
		trainMoving = true;
		if (!trainSound.playing)
			trainSound.play(true);
	}

	var startedMoving:Bool = false;

	function updateTrainPos():Void
	{
		if (trainSound.time >= 4700)
		{
			startedMoving = true;
			gf.playAnim('hairBlow');
		}

		if (startedMoving)
		{
			phillyTrain.x -= 400;

			if (phillyTrain.x < -2000 && !trainFinishing)
			{
				phillyTrain.x = -1150;
				trainCars -= 1;

				if (trainCars <= 0)
					trainFinishing = true;
			}

			if (phillyTrain.x < -4000 && trainFinishing)
				trainReset();
		}
	}

	function trainReset():Void
	{
		gf.playAnim('hairFall');
		phillyTrain.x = FlxG.width + 200;
		trainMoving = false;
		// trainSound.stop();
		// trainSound.time = 0;
		trainCars = 8;
		trainFinishing = false;
		startedMoving = false;
	}

	function lightningStrikeShit():Void
	{
		FlxG.sound.play(Paths.soundRandom('thunder_', 1, 2));
		halloweenBG.animation.play('lightning');

		lightningStrikeBeat = curBeat;
		lightningOffset = FlxG.random.int(8, 24);

		boyfriend.playAnim('scared', true);
		gf.playAnim('scared', true);
	}

	function changeLights(beat:Int):Void{

		lastChange = beat;
		lightsStop = !lightsStop;

		if(lightsStop){
			phillyTraffic.animation.play('tored');
			changeInterval = 20;
		} else {
			phillyTraffic.animation.play('togreen');
			changeInterval = 30;

			if(carWaiting == true) finishCarLights(phillyCars);
		}
	}

	function resetCar(left:Bool, right:Bool){
		if(left){
			carWaiting = false;
			carInterruptable = true;
			if (phillyCars != null) {
				FlxTween.cancelTweensOf(phillyCars);
				phillyCars.x = 1200;
				phillyCars.y = 818;
				phillyCars.angle = 0;
			}
		}

		if(right){
			car2Interruptable = true;
			if (phillyCarsBack != null) {
				FlxTween.cancelTweensOf(phillyCarsBack);
				phillyCarsBack.x = 1200;
				phillyCarsBack.y = 818;
				phillyCarsBack.angle = 0;
			}
		}
	}

	function finishCarLights(sprite:FlxSprite):Void{
		carWaiting = false;
		var duration:Float = FlxG.random.float(1.8, 3);
		var rotations:Array<Int> = [-5, 18];
		var offset:Array<Float> = [306.6, 168.3];
		var startdelay:Float = FlxG.random.float(0.2, 1.2);

		var path:Array<FlxPoint> = [
			FlxPoint.get(1950 - offset[0] - 80, 980 - offset[1] + 15),
			FlxPoint.get(2400 - offset[0], 980 - offset[1] - 50),
			FlxPoint.get(3102 - offset[0], 1127 - offset[1] + 40)
		];

		FlxTween.angle(sprite, rotations[0], rotations[1], duration, {ease: FlxEase.sineIn, startDelay: startdelay} );
		FlxTween.quadPath(sprite, path, duration, true,
		{
			ease: FlxEase.sineIn,
			startDelay: startdelay,
			onComplete: function(_) {
				carInterruptable = true;
			}
		});
	}

	function driveCarLights(sprite:FlxSprite):Void{
		carInterruptable = false;
		FlxTween.cancelTweensOf(sprite);
		var variant:Int = FlxG.random.int(1,4);
		sprite.animation.play('car' + variant);
		var extraOffset = [0, 0];
		var duration:Float = 2;

		switch(variant){
			case 1:
				duration = FlxG.random.float(1, 1.7);
			case 2:
				extraOffset = [20, -15];
				duration = FlxG.random.float(0.9, 1.5);
			case 3:
				extraOffset = [30, 50];
				duration = FlxG.random.float(1.5, 2.5);
			case 4:
				extraOffset = [10, 60];
				duration = FlxG.random.float(1.5, 2.5);
		}
		
		var rotations:Array<Int> = [-7, -5];
		var offset:Array<Float> = [306.6, 168.3];
		sprite.offset.set(extraOffset[0], extraOffset[1]);

		var path:Array<FlxPoint> = [
			FlxPoint.get(1500 - offset[0] - 20, 1049 - offset[1] - 20),
			FlxPoint.get(1770 - offset[0] - 80, 994 - offset[1] + 10),
			FlxPoint.get(1950 - offset[0] - 80, 980 - offset[1] + 15)
		];

		FlxTween.angle(sprite, rotations[0], rotations[1], duration, {ease: FlxEase.cubeOut} );
		FlxTween.quadPath(sprite, path, duration, true,
		{
			ease: FlxEase.cubeOut,
			onComplete: function(_) {
				carWaiting = true;
				if(lightsStop == false) finishCarLights(phillyCars);
			}
		});
	}

	function driveCar(sprite:FlxSprite):Void{
		carInterruptable = false;
		FlxTween.cancelTweensOf(sprite);
		var variant:Int = FlxG.random.int(1,4);
		sprite.animation.play('car' + variant);

		var extraOffset = [0, 0];
		var duration:Float = 2;

		switch(variant){
			case 1:
				duration = FlxG.random.float(1, 1.7);
			case 2:
				extraOffset = [20, -15];
				duration = FlxG.random.float(0.6, 1.2);
			case 3:
				extraOffset = [30, 50];
				duration = FlxG.random.float(1.5, 2.5);
			case 4:
				extraOffset = [10, 60];
				duration = FlxG.random.float(1.5, 2.5);
		}

		var offset:Array<Float> = [306.6, 168.3];
		sprite.offset.set(extraOffset[0], extraOffset[1]);

		var rotations:Array<Int> = [-8, 18];

		var path:Array<FlxPoint> = [
			FlxPoint.get(1570 - offset[0], 1049 - offset[1] - 30),
			FlxPoint.get(2400 - offset[0], 980 - offset[1] - 50),
			FlxPoint.get(3102 - offset[0], 1127 - offset[1] + 40)
		];

		FlxTween.angle(sprite, rotations[0], rotations[1], duration, null);
		FlxTween.quadPath(sprite, path, duration, true,
		{
			ease: null,
			onComplete: function(_) {
				carInterruptable = true;
			}
		});
	}

	function driveCarBack(sprite:FlxSprite):Void{
		car2Interruptable = false;
		FlxTween.cancelTweensOf(sprite);
		var variant:Int = FlxG.random.int(1,4);
		sprite.animation.play('car' + variant);

		var extraOffset = [0, 0];
		var duration:Float = 2;

		switch(variant){
			case 1:
				duration = FlxG.random.float(1, 1.7);
			case 2:
				extraOffset = [20, -15];
				duration = FlxG.random.float(0.6, 1.2);
			case 3:
				extraOffset = [30, 50];
				duration = FlxG.random.float(1.5, 2.5);
			case 4:
				extraOffset = [10, 60];
				duration = FlxG.random.float(1.5, 2.5);
		}

		var offset:Array<Float> = [306.6, 168.3];
		sprite.offset.set(extraOffset[0], extraOffset[1]);

		var rotations:Array<Int> = [18, -8];

		var path:Array<FlxPoint> = [
			FlxPoint.get(3102 - offset[0], 1127 - offset[1] + 60),
			FlxPoint.get(2400 - offset[0], 980 - offset[1] - 30),
			FlxPoint.get(1570 - offset[0], 1049 - offset[1] - 10)
		];

		FlxTween.angle(sprite, rotations[0], rotations[1], duration, null);
		FlxTween.quadPath(sprite, path, duration, true,
		{
			ease: null,
			onComplete: function(_) {
				car2Interruptable = true;
			}
		});
	}

	var LIGHTNING_FULL_DURATION = 1.5;
	var LIGHTNING_FADE_DURATION = 0.3;
	var LIGHTNING_HOLD_DURATION = 0.15;
	var CHARACTER_DARKEN_COLOR = 0xFF404040;

    /** Optional engine-owned Haxe rules. Mod-defined note behaviors use
        the existing HScript registry instead of a separate JSON format. */
    function defineNativeNoteActions():Void {
        // Example: nativeNoteActions.setRule("my-note", "playerHit",
        //     {player: "gesture", opponent: "reaction", front: "bf"});
    }

    function initializeNativeNoteActions():Void {
        nativeNoteActions = new NativeNoteActions();
        nativeNoteSounds = new Map();
        combatAttackVariant = [0, 0];
        combatCounterUntil = [-1, -1];
        combatChargeUntil = [-1, -1];
        combatActivePoses = new Map();
        combatPoseReports = new Map();
        combatPhaseReports = new Map();
        combatLastHeadTime = -1;
        combatFinalLocked = false;
        defineNativeNoteActions();
        // Resolve existing local sound effects once, before notes start.
        for (rule in nativeNoteActions.all()) {
            if (rule.sound == "") continue;
            var id = rule.soundLibrary + ":" + rule.sound;
            if (nativeNoteSounds.exists(id)) continue;
            try {
                var loaded:Sound = null;
                #if sys
                var file = ModPaths.modFolder("sounds/" + rule.sound + "." + Paths.SOUND_EXT);
                if (ModPaths.exists(file)) loaded = Sound.fromFile(ModPaths.physicalPath(file));
                #end
                if (loaded == null) {
                    var asset = Paths.sound(rule.sound, rule.soundLibrary == "" ? null : rule.soundLibrary);
                    if (openfl.utils.Assets.exists(asset, openfl.utils.AssetType.SOUND))
                        loaded = openfl.utils.Assets.getSound(asset);
                }
                nativeNoteSounds.set(id, loaded);
                if (loaded == null) Logger.warn("Native note SFX not found: " + id);
            } catch (error:Dynamic) {
                nativeNoteSounds.set(id, null);
                Logger.warn("Native note SFX could not load: " + id + ": " + error);
            }
        }
    }

    function playNativeNoteAnimation(character:Character, name:String, lock:Bool):Bool {
        if (character == null || name == null || character.animation.getByName(name) == null) return false;
        if (lock) return character.playAction(name);
        character.playAnim(name, true);
        character.holdTimer = 0;
        return true;
    }

    /** Translate external chart identifiers into the engine's own actions.
        Exact identifiers only: unrelated weekend-1 notes still use their
        original handlers. The aliases do not import external action rules. */
    public static function resolveCombatNoteType(type:String):String {
        if (type == null) return null;
        return switch (StringTools.trim(type).toLowerCase()) {
            case "combat-strike", "weekend-1-punchlow", "weekend-1-punchlowblocked",
                 "weekend-1-punchlowdodged", "weekend-1-punchlowspin",
                 "weekend-1-punchhigh", "weekend-1-punchhighblocked",
                 "weekend-1-punchhighdodged", "weekend-1-punchhighspin":
                "combat-strike";
            case "combat-guard", "weekend-1-blockhigh", "weekend-1-blocklow",
                 "weekend-1-blockspin":
                "combat-guard";
            case "combat-dodge", "weekend-1-dodgehigh", "weekend-1-dodgelow",
                 "weekend-1-dodgespin":
                "combat-dodge";
            case "combat-feint", "weekend-1-fakeout":
                "combat-feint";
            case "combat-recoil", "weekend-1-hithigh", "weekend-1-hitlow",
                 "weekend-1-hitspin":
                "combat-recoil";
            case "combat-counter", "weekend-1-picouppercut", "weekend-1-darnelluppercut":
                "combat-counter";
            case "combat-charge", "weekend-1-picouppercutprep",
                 "weekend-1-darnelluppercutprep":
                "combat-charge";
            case "combat-taunt", "weekend-1-taunt":
                "combat-taunt";
            case "combat-recover", "weekend-1-idle":
                "combat-recover";
            default:
                null;
        };
    }

    function nextCombatAttack(side:Int):String {
        var name = switch (combatAttackVariant[side]) {
            case 0: "combatAttackA";
            case 1: "combatAttackB";
            case 2: "combatAttackC";
            default: "combatAttackD";
        };
        combatAttackVariant[side] = (combatAttackVariant[side] + 1) % 4;
        return name;
    }

    /** Compatibility names for semantic poses, independent of chart IDs.
        Prefer the character's authored combat* names, then try names that
        an existing character may already provide. No frames are generated. */
    static function combatPoseAliases(name:String):Array<String> {
        return switch (name) {
            case "combatAttackA": ["attackA", "attack1", "punch1", "punchHigh1", "punchLow1", "attack", "punch"];
            case "combatAttackB": ["attackB", "attack2", "punch2", "punchLow2", "punchHigh2", "attack", "punch", "punch1", "punchHigh1", "punchLow1"];
            case "combatAttackC": ["combatAttackA", "attackC", "attack3", "punch3", "punchLow1", "attackA", "attack1", "punchHigh1", "attack", "punch"];
            case "combatAttackD": ["combatAttackB", "attackD", "attack4", "punch4", "punchHigh2", "attackB", "attack2", "punchLow2", "attack", "punch"];
            case "combatBurst": ["burst", "heavyAttack", "uppercut", "uppercutPunch"];
            case "combatGuard": ["guard", "block"];
            case "combatEvade": ["evade", "dodge"];
            case "combatFeint": ["feint", "fakeout", "fakeHit"];
            case "combatTaunt": ["taunt", "challenge", "pissed"];
            case "combatCounter": ["counter", "counterAttack", "uppercut", "uppercutPunch"];
            case "combatPrepare": ["prepare", "charge", "uppercutPrep"];
            case "combatRecoil": ["recoil", "hurt", "hit", "hitLow", "hitHigh", "hitSpin"];
            case "combatStagger": ["stagger", "hurt", "hit", "hitSpin", "hitHigh", "hitLow"];
            case "combatHeavyRecoil": ["heavyRecoil", "heavyHit", "uppercutHit", "stagger", "hitSpin", "hurt"];
            case "combatPressure": ["pressure"];
            case "combatOverreach": ["overreach"];
            case "combatPunish": ["punish"];
            case "combatFumble": ["fumble", "hurt", "hit", "hitLow", "hitHigh"];
            case "combatRecover": ["recover", "idle"];
            default: [];
        };
    }

    function resolveCombatPose(character:Character, name:String, fallback:String):String {
        if (character == null || name == null) return null;
        if (character.animation.getByName(name) != null) return name;
        // An authored fallback is preferred over a legacy name.
        if (fallback != null && character.animation.getByName(fallback) != null) return fallback;
        for (alias in combatPoseAliases(name))
            if (character.animation.getByName(alias) != null) return alias;
        if (fallback != null && fallback != name)
            for (alias in combatPoseAliases(fallback))
                if (character.animation.getByName(alias) != null) return alias;
        return null;
    }

    /** Lock one-shot animations, but never trap a character in an action loop.
        Missing poses fall back to another authored pose or the normal note. */
    function playCombatPose(character:Character, name:String, ?fallback:String, retainFinal:Bool = false):Bool {
        if (character == null || name == null) return false;
        var chosen = resolveCombatPose(character, name, fallback);
        var reportKey = character.curCharacter + ":" + name + ":" + fallback;
        if (!combatPoseReports.exists(reportKey)) {
            combatPoseReports.set(reportKey, true);
            if (chosen == null)
                Logger.warn("Combat pose missing: " + character.curCharacter + " / " + name
                    + "; falling back to normal note animation");
            else if (chosen != name)
                Logger.debug("Combat pose resolved: " + character.curCharacter + " / " + name + " -> " + chosen);
        }
        if (chosen == null) return false;
        // A recovery idle is not a locked action. Everything else may finish
        // its intro and use a bounded continuation without becoming stuck.
        var holdSeconds = Math.isFinite(Conductor.crochet)
            ? FlxMath.bound(Conductor.crochet / 1000, 0.12, 0.65) : 0.3;
        if (chosen == "idle") {
            if (!playNativeNoteAnimation(character, chosen, false)) return false;
        } else if (!character.playBoundedAction(chosen, holdSeconds, retainFinal)) return false;
        combatActivePoses.set(character, chosen);
        return true;
    }

    function hasActiveCombatPose(character:Character):Bool {
        if (character == null || character.animation.curAnim == null) return false;
        var chosen = combatActivePoses.get(character);
        var current = character.animation.curAnim.name;
        return chosen != null && (current == chosen || current == chosen + "-loop" || current == chosen + "-hold");
    }

    function releaseMissingCombatPose(character:Character):Void {
        if (character == null) return;
        if (hasActiveCombatPose(character)) character.releaseAction();
        combatActivePoses.remove(character);
    }

    /** An explicit action interrupts the previous action. Sustain segments
        never spend a charge, advance alternation or trigger another reaction. */
    function handleCombatNote(note:Note, type:String, phase:String):Bool {
        // Late misses of earlier notes must not overwrite a completed finale.
        if (combatFinalLocked && note.strumTime < combatLastHeadTime - 0.001) return true;
        if (note.isSustainNote) {
            var character:Character = phase == "opponentHit" ? dad : boyfriend;
            // Keep a currently playing combat pose; otherwise use the normal hold.
            return character != null && (character.isHoldingFinalPose() || (hasActiveCombatPose(character) && !character.animation.curAnim.finished));
        }

        var side:Int = phase == "opponentHit" ? 1 : 0;
        var other:Int = 1 - side;
        var actor:Character = side == 0 ? boyfriend : dad;
        var partner:Character = side == 0 ? dad : boyfriend;
        var actorFront:String = side == 0 ? "bf" : "dad";
        var partnerFront:String = side == 0 ? "dad" : "bf";
        var now:Float = Conductor.songPosition;
        var beatMs:Float = Math.isFinite(Conductor.crochet) && Conductor.crochet > 0
            ? Conductor.crochet : 500;

        var actorPose:String = null;
        var actorFallback:String = null;
        var partnerPose:String = null;
        var partnerFallback:String = null;
        var front:String = actorFront;
        var impact:Float = 0;

        if (phase == "miss") {
            // Misses retain the usual score/health penalty in noteMiss().
            combatCounterUntil[side] = -1;
            combatChargeUntil[side] = -1;
            if (type == "combat-charge" || type == "combat-recover" || type == "combat-taunt") {
                actorPose = "combatFumble";
                actorFallback = "combatStagger";
            } else {
                actorPose = "combatStagger";
                actorFallback = "combatRecoil";
                partnerPose = "combatPunish";
                partnerFallback = nextCombatAttack(other);
                front = partnerFront;
                impact = 0.0018;
            }
        } else {
            switch (type) {
                case "combat-strike":
                    actorFallback = nextCombatAttack(side);
                    var charged = combatChargeUntil[side] >= 0 && combatChargeUntil[side] >= now;
                    combatChargeUntil[side] = -1;
                    actorPose = charged ? "combatBurst" : actorFallback;
                    partnerPose = charged ? "combatHeavyRecoil" : "combatRecoil";
                    partnerFallback = "combatRecoil";
                    impact = charged ? 0.0035 : 0.0014;

                case "combat-guard":
                    actorPose = "combatGuard";
                    partnerPose = "combatPressure";
                    partnerFallback = nextCombatAttack(other);
                    combatCounterUntil[side] = now + beatMs;
                    impact = 0.0007;

                case "combat-dodge":
                    actorPose = "combatEvade";
                    partnerPose = "combatOverreach";
                    partnerFallback = nextCombatAttack(other);
                    combatCounterUntil[side] = now + 1.5 * beatMs;

                case "combat-feint":
                    // A feint is a short setup, not an ordinary dodge.
                    actorPose = "combatFeint";
                    actorFallback = "combatEvade";
                    combatCounterUntil[side] = now + 0.75 * beatMs;

                case "combat-taunt":
                    actorPose = "combatTaunt";
                    actorFallback = "combatPrepare";
                    combatChargeUntil[side] = now + 1.25 * beatMs;

                case "combat-recoil":
                    // A timed reaction is still a normal successful note.
                    // Give the reacting side a brief chance to counterattack.
                    actorPose = "combatRecoil";
                    actorFallback = "combatStagger";
                    partnerPose = "combatPressure";
                    partnerFallback = nextCombatAttack(other);
                    front = partnerFront;
                    combatChargeUntil[side] = -1;
                    combatCounterUntil[side] = now + 0.5 * beatMs;
                    impact = 0.0012;

                case "combat-counter":
                    var ready = combatCounterUntil[side] >= 0 && combatCounterUntil[side] >= now;
                    var charged = combatChargeUntil[side] >= 0 && combatChargeUntil[side] >= now;
                    var powered = ready || charged;
                    combatCounterUntil[side] = -1;
                    combatChargeUntil[side] = -1;
                    actorFallback = nextCombatAttack(side);
                    actorPose = powered ? "combatCounter" : actorFallback;
                    partnerPose = powered ? "combatHeavyRecoil" : "combatRecoil";
                    partnerFallback = "combatRecoil";
                    impact = powered ? 0.003 : 0.0014;

                case "combat-charge":
                    actorPose = "combatPrepare";
                    combatChargeUntil[side] = now + 2 * beatMs;

                case "combat-recover":
                    actorPose = "combatRecover";
                    actorFallback = "idle";
                    combatChargeUntil[side] = -1;
                    combatCounterUntil[side] = -1;
            }
        }

        // Do not replace the input's immediate miss pose with a late chart miss.
        var retainFinal = CoolUtil.isFinalHead(note.strumTime,combatLastHeadTime,note.isSustainNote);
        var skipActor = phase == "miss" && missPressThisFrame && !retainFinal;
        var animated = !skipActor && playCombatPose(actor, actorPose, actorFallback, retainFinal);
        var reacted = playCombatPose(partner, partnerPose, partnerFallback, retainFinal);
        if (retainFinal && (actor.isHoldingFinalPose() || partner.isHoldingFinalPose()))
            combatFinalLocked = true;
        if (!animated && !skipActor) releaseMissingCombatPose(actor);
        // Report the first live dispatch in each phase, not every note.
        if (!combatPhaseReports.exists(phase)) {
            combatPhaseReports.set(phase, true);
            Logger.info("Combat dispatch: " + phase + " / " + note.noteType + " -> " + type
                + " (actor pose=" + animated + ", reaction=" + reacted + ")");
        }
        if (animated || reacted) {
            setCharacterOnTop(front);
            if (impact > 0 && Config.camZooms && camGame != null)
                camGame.shake(impact, 0.10);
        }

        // Only suppress the ordinary sing/miss if this side got its own pose.
        return animated || skipActor;
    }

    function dispatchNoteBehavior(note:Note, phase:String):Bool {
        var rule = nativeNoteActions.get(note.noteType, phase);
        if (rule == null) {
            var type = resolveCombatNoteType(note.noteType);
            if (type != null) return handleCombatNote(note, type, phase);
            return noteBehaviors.run(note.noteType, phase, note);
        }
        // Head-only actions don't replay sounds or alternate poses every
        // sustain tick. They can still suppress the ordinary sing pose.
        if (note.isSustainNote && !rule.repeatOnSustain) return rule.suppressDefault;
        var playerName = nativeNoteActions.nextAnimation(note.noteType, phase, "player", rule.player);
        var opponentName = nativeNoteActions.nextAnimation(note.noteType, phase, "opponent", rule.opponent);
        var gfName = nativeNoteActions.nextAnimation(note.noteType, phase, "gf", rule.gf);
        playNativeNoteAnimation(boyfriend, playerName, rule.lock);
        playNativeNoteAnimation(dad, opponentName, rule.lock);
        playNativeNoteAnimation(gf, gfName, rule.lock);
        if (rule.front != "") setCharacterOnTop(rule.front);
        if (rule.shake > 0 && rule.shakeDuration > 0) camGame.shake(rule.shake, rule.shakeDuration);
        if (rule.sound != "") {
            var sound = nativeNoteSounds.get(rule.soundLibrary + ":" + rule.sound);
            if (sound != null) FlxG.sound.play(sound, rule.volume);
        }
        return rule.suppressDefault;
    }

    /** Change layer order without moving any other stage sprites. */
    public function setCharacterOnTop(target:String):Bool {
        if (target == null || boyfriendGroup == null || dadGroup == null) return false;
        var mode = StringTools.trim(target).toLowerCase();
        if (mode != "bf" && mode != "dad") return false;
        var bfIndex = members.indexOf(boyfriendGroup);
        var dadIndex = members.indexOf(dadGroup);
        if (bfIndex < 0 || dadIndex < 0) return false;
        if ((mode == "bf" && bfIndex < dadIndex) || (mode == "dad" && dadIndex < bfIndex)) {
            members[bfIndex] = dadGroup;
            members[dadIndex] = boyfriendGroup;
        }
        return true;
    }

    /** Rain control is available when a stage already installed its shader.
        Each property owns its tween; a new request cancels only that tween. */
    public function setRainIntensity(value:Float, duration:Float = 0):Bool {
        if (rainShader == null || !Math.isFinite(value) || !Math.isFinite(duration) || duration < 0) return false;
        rainIntensityExplicit = true;
        if (rainIntensityTween != null && !rainIntensityTween.finished) rainIntensityTween.cancel();
        rainIntensityTween = null;
        var intensity = FlxMath.bound(value, 0, 1);
        if (duration == 0) rainShader.uIntensity = intensity;
        else rainIntensityTween = FlxTween.tween(rainShader, {uIntensity: intensity}, duration, {ease: FlxEase.quadInOut});
        return true;
    }

    function rainEventEase(name:String):Float->Float {
        return switch (StringTools.trim(name).toLowerCase()) {
            case "linear": FlxEase.linear;
            case "quadin": FlxEase.quadIn;
            case "quadout": FlxEase.quadOut;
            default: FlxEase.quadInOut;
        };
    }

    public function setRainSpeed(value:Float, duration:Float = 0, ?ease:Float->Float):Bool {
        if (rainShader == null || !Math.isFinite(value) || !Math.isFinite(duration) || duration < 0) return false;
        if (rainSpeedTween != null && !rainSpeedTween.finished) rainSpeedTween.cancel();
        rainSpeedTween = null;
        var speed = FlxMath.bound(value, 0, 10);
        if (duration == 0) rainShader.timeScale = speed;
        else rainSpeedTween = FlxTween.tween(rainShader, {timeScale: speed}, duration, {ease: ease == null ? FlxEase.quadInOut : ease});
        return true;
    }

    public function setLightningEnabled(enabled:Bool):Void {
        lightningActive = enabled;
    }

    public function triggerLightning():Bool {
        if (isChartSeeking || lightning == null || scrollingSkyAdd == null
            || streetBlurMultiply == null || additionalLighten == null
            || boyfriend == null || dad == null || gf == null) return false;
        lightningStrike();
        return true;
    }

	function lightningStrike(?tag:String):Void{
        for (t in lightningTweens) if (t != null && !t.finished) t.cancel();
        lightningTweens = [];
        if (lightningSound != null && lightningSound.playing) lightningSound.stop();
		scrollingSkyAdd.visible = true;
		scrollingSkyAdd.alpha = 0.8;
		lightningTweens.push(FlxTween.tween(scrollingSkyAdd, {alpha: 0.0}, LIGHTNING_FULL_DURATION, {startDelay: LIGHTNING_HOLD_DURATION, onComplete: cleanupLightning}));

		streetBlurMultiply.visible = true;
		streetBlurMultiply.alpha = 0.8;
		lightningTweens.push(FlxTween.tween(streetBlurMultiply, {alpha: 0.0}, LIGHTNING_FULL_DURATION, {startDelay: LIGHTNING_HOLD_DURATION}));

		additionalLighten.visible = true;
		additionalLighten.alpha = 0.5;
		lightningTweens.push(FlxTween.tween(additionalLighten, {alpha: 0.0}, LIGHTNING_FADE_DURATION, {startDelay: LIGHTNING_HOLD_DURATION}));

		lightning.visible = true;
		lightning.animation.play('strike', true);

		if(FlxG.random.bool(65)){
			lightning.x = FlxG.random.int(-250, 280);
		}else{
			lightning.x = FlxG.random.int(780, 900);
		}

		boyfriend.color = CHARACTER_DARKEN_COLOR;
		dad.color = CHARACTER_DARKEN_COLOR;
		gf.color = CHARACTER_DARKEN_COLOR;

		lightningTweens.push(FlxTween.color(boyfriend, LIGHTNING_FADE_DURATION, CHARACTER_DARKEN_COLOR, 0xFFDEDEDE, {startDelay: LIGHTNING_HOLD_DURATION}));
		lightningTweens.push(FlxTween.color(dad, LIGHTNING_FADE_DURATION, CHARACTER_DARKEN_COLOR, 0xFFDEDEDE, {startDelay: LIGHTNING_HOLD_DURATION}));
		lightningTweens.push(FlxTween.color(gf, LIGHTNING_FADE_DURATION, CHARACTER_DARKEN_COLOR, 0xFF888888, {startDelay: LIGHTNING_HOLD_DURATION}));

		lightningSound = FlxG.sound.play(Paths.sound("Lightning" + FlxG.random.int(1, 3), "weekend1"));
	}

	function cleanupLightning(tween:FlxTween) {
		scrollingSkyAdd.visible = false;
		streetBlurMultiply.visible = false;
		additionalLighten.visible = false;
		lightning.visible = false;
	}

	function slowRain(tag:String):Void{
		setRainSpeed(0.07, 2.5, FlxEase.quadOut);
	}

	function normalRain(tag:String):Void{
		setRainSpeed(1, Conductor.crochet / 1000, FlxEase.quadIn);
	}

	function toggleLightning(tag:String):Void{
		setLightningEnabled(!lightningActive);
	}

    function sectionForStep():Int {
        return automationTimeline == null || curStep < 0 ? Math.floor(curStep / 16) : automationTimeline.sectionAtStep(curStep);
    }

    override function destroy():Void {
        cinematicOverlay.remove();
        destroyingPlayState = true;
        if (videoSession != null) videoSession.cancel();
        videoSession = null;
        runVideo = false;
        disposeVideoPlayer();
        removeVideoCover();
        finishChartSeekManagers();
		#if sys
		callOnScripts("destroy", []);
        for (script in scripts) if (script != null) script.disposePython();
        system.python.PythonScript.clearStrums();
		#end
        if (startedInChartEditor) {
            // The unspawned notes are not members of the state's FlxGroup.
            for (note in unspawnNotes) if (note != null) note.destroy();
            unspawnNotes = [];
        }
        modifierManager.clear();
        noteBehaviors.clear();
        nativeNoteSounds = new Map();
        if (rainIntensityTween != null && !rainIntensityTween.finished) rainIntensityTween.cancel();
        if (rainSpeedTween != null && !rainSpeedTween.finished) rainSpeedTween.cancel();
        for (t in lightningTweens) if (t != null && !t.finished) t.cancel();
        lightningTweens = [];
        if (instance == this) Stage.reset();
        Conductor.clearTempoAutomation();
        super.destroy();
	}

	override function stepHit()
	{
        // Audio can briefly report a time slightly before the destination.
        // Do not call a script/engine event already executed in replay.
        if (startedInChartEditor && chartSeekTarget > 0 && curStep < seekReplayStep) return;
        if (automationTimeline != null) curSection = sectionForStep();
		super.stepHit();

		#if sys
        publishScriptTiming(sectionForStep());
		callOnScripts("stepHit", [curStep]);
		#end

		if (!startingSong && !paused && !chartSeekAudioPending && FlxG.sound.music != null
            && FlxG.sound.music.playing && (FlxG.sound.music.time > Conductor.songPosition + 20
                || FlxG.sound.music.time < Conductor.songPosition - 20))
		{
			resyncVocals();
		}

        if (meterChart && automationTimeline != null && curStep >= 0) {
            var sec = sectionForStep();
            var meter = system.TimeSignature.of(SONG.notes[sec]);
            var local = curStep - automationTimeline.steps[sec];
            if (local % system.TimeSignature.barSteps(meter) == 0
                && Config.camZooms && camZooming && FlxG.camera.zoom < 1.35) {
                FlxG.camera.zoom += 0.015;
                camHUD.zoom += 0.03;
            }
        }
        applyBuiltInStepEvents();
    }

    private function applyBuiltInStepEvents():Void {
        if (SONG.song.toLowerCase() == "2hot") {
			var pozShit:FlxPoint = new FlxPoint(FlxMath.lerp(dad.getMidpoint().x + 150 + dad.cameraOffset[0], boyfriend.getMidpoint().x - 100 + boyfriend.cameraOffset[0], 0.5),
			    FlxMath.lerp(dad.getMidpoint().y - 100 + dad.cameraOffset[1], boyfriend.getMidpoint().y - 100 + boyfriend.cameraOffset[1], 0.5));

			if (curStep == 115 || curStep == 499 || curStep == 627 || curStep == 979 || curStep == 1043 || curStep == 1427) {
				FlxTween.tween(camFollowPos, {x: pozShit.x, y: pozShit.y - 100}, 1.9, { ease: FlxEase.expoOut });
			} else if (curStep == 116 || curStep == 500 || curStep == 628 || curStep == 980 || curStep == 1044 || curStep == 1428) {
				FlxTween.tween(this, {defaultCamZoom: 0.68}, (Conductor.crochet/1000) * 2, { ease: FlxEase.quadInOut });
			// } else if (curStep == 130 || curStep == 514 || curStep == 642 || curStep == 994 || curStep == 1058 || curStep == 1442) {
			// 	FlxTween.tween(this, {defaultCamZoom: 0.75}, 1.9, { ease: FlxEase.expoOut });
			}
		}

		if (dad.curCharacter == 'tankman' && SONG.song.toLowerCase() == 'ugh')
		{
			if (curStep == 59 || curStep == 443 || curStep == 523 || curStep == 827)
			{
				dad.addOffset("singUP", -15, -8);
				dad.animation.getByName('singUP').frames = dad.animation.getByName('singUP-alt').frames;
			}
			if (curStep == 64 || curStep == 448 || curStep == 528 || curStep == 832)
			{
				dad.addOffset("singUP", 48, 54);
				dad.animation.getByName('singUP').frames = dad.animation.getByName('singUP-2').frames;
			}
		}

		if (dad.curCharacter == 'tankman' && curStep > 734 && SONG.song.toLowerCase() == 'stress')
		{
			if (curStep == 735)
				tankmangood = 1;
			if (curStep == 763)
				tankmangood = 0;
		}
	}

	var lightningStrikeBeat:Int = 0;
	var lightningOffset:Int = 8;

	override function beatHit()
	{
		super.beatHit();
        if (automationTimeline != null) curSection = sectionForStep();

		#if sys
        publishScriptTiming(sectionForStep());
		callOnScripts("beatHit", [curBeat]);
		#end

		if (generatedMusic)
		{
			notes.sort(FlxSort.byY, FlxSort.DESCENDING);
		}

		if (SONG.notes[sectionForStep()] != null)
		{
			if (Conductor.tempoMap == null && SONG.notes[sectionForStep()].changeBPM)
			{
				Conductor.changeBPM(SONG.notes[sectionForStep()].bpm);
				FlxG.log.add('CHANGED BPM!');
			}
		}
		// FlxG.log.add('change bpm' + SONG.notes[sectionForStep()].changeBPM);
		wiggleShit.update(Conductor.crochet);

		// HARDCODING FOR MILF ZOOMS!
		if (Config.camZooms && curSong.toLowerCase() == 'milf' && curBeat >= 168 && curBeat < 200 && camZooming && FlxG.camera.zoom < 1.35)
		{
			FlxG.camera.zoom += 0.015;
			camHUD.zoom += 0.03;
		}

		if (!meterChart && Config.camZooms && camZooming && FlxG.camera.zoom < 1.35 && curBeat % 4 == 0)
		{
			FlxG.camera.zoom += 0.015;
			camHUD.zoom += 0.03;
		}



		iconP1.scale.set(1.2, 1.2);
		iconP2.scale.set(1.2, 1.2);

		if (Config.botplay) {
			botplayTxt.scale.set(1.2, 1.2);
		}

		if (gf != null && curBeat % Math.round(gfSpeed * gf.danceEveryNumBeats) == 0 && !gf.stunned && gf.animation.curAnim != null && gf.animation.curAnim.name != null && !gf.animation.curAnim.name.startsWith("sing") && !gf.stunned && gf.canAutoAnim)
		{
			gf.dance();
		}

		if (curBeat % boyfriend.danceEveryNumBeats == 0 && boyfriend.animation.curAnim != null && !boyfriend.animation.curAnim.name.startsWith('sing') && !boyfriend.stunned && boyfriend.canAutoAnim)
		{
			boyfriend.dance();
		}

		if (curBeat % dad.danceEveryNumBeats == 0 && dad.animation.curAnim != null && !dad.animation.curAnim.name.startsWith('sing') && !dad.stunned && dad.canAutoAnim)
		{
			dad.dance();
		}

		if (curBeat % 8 == 7 && curSong == 'Bopeebo')
		{
			boyfriend.playAnim('hey', true);
		}

		if (curBeat % 16 == 15 && SONG.song == 'Tutorial' && dad.curCharacter == 'gf' && curBeat > 16 && curBeat < 48)
		{
			boyfriend.playAnim('hey', true);
			dad.playAnim('cheer', true);
		}

		abot.bop();

		if (gf != null && gfVersion == "nene" && SONG.song.toLowerCase() != "blazin")
		{
			var animName = gf.animation.curAnim != null ? gf.animation.curAnim.name : "";
		
			if (health < 0.4)
			{
				if (!gf.knifeRaised)
				{
					gf.knifeRaised = true;
					gf.finishedLowering = false;
					gf.danceLockout = true;
					gf.blinkTime = FlxG.random.float(gf.BLINK_MIN, gf.BLINK_MAX);
					gf.playAnim("raiseKnife", true);
				}

				else if (gf.knifeRaised && animName == "raiseKnife" && gf.animation.curAnim.finished)
				{
					gf.playAnim("idleKnife", true);
				}
			}
			else if (health >= 0.4)
			{
				if (gf.knifeRaised && (animName == "idleKnife" || animName == "sad"))
				{
					gf.playAnim("lowerKnife", true);
					gf.knifeRaised = false;
					gf.finishedLowering = false;
					gf.danceLockout = true;
				}
				else if (animName == "lowerKnife" && gf.animation.curAnim.finished)
				{
					gf.finishedLowering = true;
					gf.danceLockout = false;
					gf.dance();
				}
			}

			if (gf.finishedLowering)
			{
				gf.finishedLowering = false;
				gf.danceLockout = false;
			}
		}

		foregroundSprites.forEach(function(spr:BGSprite)
		{
			spr.dance();
		});

		switch (curStage)
		{
			case 'school':
				bgGirls.dance();

			case 'mall':
				upperBoppers.animation.play('bop', true);
				bottomBoppers.animation.play('bop', true);
				santa.animation.play('idle', true);

			case 'limo':
				grpLimoDancers.forEach(function(dancer:BackgroundDancer)
				{
					dancer.dance();
				});

				if (FlxG.random.bool(10) && fastCarCanDrive)
					fastCarDrive();
			case "philly":
				if (!trainMoving)
					trainCooldown += 1;

				if (curBeat % 4 == 0)
				{
					phillyCityLights.forEach(function(light:FlxSprite)
					{
						light.visible = false;
					});

					curLight = FlxG.random.int(0, phillyCityLights.length - 1);

					phillyCityLights.members[curLight].visible = true;
					// phillyCityLights.members[curLight].alpha = 1;
				}

				if (curBeat % 8 == 4 && FlxG.random.bool(30) && !trainMoving && trainCooldown > 8)
				{
					trainCooldown = FlxG.random.int(-4, 0);
					trainStart();
				}
			case 'tank':
				tankWatchtower.dance();
			case "phillyStreets":
				if (FlxG.random.bool(10) && curBeat != (lastChange + changeInterval) && carInterruptable == true){
					if(lightsStop == false){
						driveCar(phillyCars);
					}
					else{
						driveCarLights(phillyCars);
					}
				}

				if(FlxG.random.bool(10) && curBeat != (lastChange + changeInterval) && car2Interruptable == true && lightsStop == false) driveCarBack(phillyCarsBack);

				if (curBeat == (lastChange + changeInterval)) changeLights(curBeat);
		}

		if (isHalloween && FlxG.random.bool(10) && curBeat > lightningStrikeBeat + lightningOffset)
		{
			lightningStrikeShit();
		}
	}

	var curLight:Int = 0;
}
