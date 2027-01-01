package states.editors.charting;

import game.Event;
import game.Event.ChartEvent;
import game.Event.EventListData;
import system.Conductor.BPMChangeEvent;
import system.Section.SwagSection;
import system.TimeSignature;
import system.Song.SwagSong;
import states.editors.charting.ChartEditorCatalog.ChartFile;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.addons.display.FlxGridOverlay;
import flixel.addons.ui.FlxInputText;
import flixel.addons.ui.FlxUI9SliceSprite;
import flixel.addons.ui.FlxUI;
import flixel.addons.ui.FlxUICheckBox;
import flixel.addons.ui.FlxUIDropDownMenu;
import flixel.addons.ui.FlxUIInputText;
import flixel.addons.ui.FlxUINumericStepper;
import flixel.addons.ui.FlxUITabMenu;
import flixel.addons.ui.FlxUITooltip.FlxUITooltipStyle;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.group.FlxGroup;
import flixel.math.FlxMath;
import flixel.math.FlxPoint;
import flixel.system.FlxSound;
import flixel.text.FlxText;
import flixel.ui.FlxButton;
import flixel.ui.FlxSpriteButton;
import flixel.util.FlxColor;
import haxe.Json;
import lime.utils.Assets;
import openfl.events.IOErrorEvent;
import openfl.media.Sound;
import openfl.media.SoundChannel;
import openfl.media.SoundTransform;
import openfl.net.FileReference;
import openfl.utils.ByteArray;

using StringTools;

class ChartingEditorState extends MusicBeatState
{
	var _file:FileReference;

	var UI_box:FlxUITabMenu;

	var validEvents:Array<EventListData> = [
		{ eventName: "bpm change", var1Hint: "New BPM", var2Hint: null, info: "Changes the song tempo (use section BPM or automation with explicit Time Signature)" },
		{ eventName: "play animation", var1Hint: "Animation name", var2Hint: "Target (e.g., bf, dad)", info: "Plays a character's animation" },
		{ eventName: "camera follow pos", var1Hint: "X (blank = auto)", var2Hint: "Y (blank = auto)", info: "Smoothly locks camera position; leave both blank to release" },
        { eventName: "camera focus", var1Hint: "auto / bf / dad / gf / center", var2Hint: null, info: "Follow a performer or frame both with center, until the next focus event" },
        { eventName: "camera offset", var1Hint: "X;Y (world px)", var2Hint: "duration;ease (e.g. 2b;sineInOut)", info: "Smooth offset from the regular camera follow point; 0;0 returns to center." },
        { eventName: "camera zoom", var1Hint: "Game;HUD (multipliers)", var2Hint: "duration;ease (e.g. 1b;quadOut)", info: "Tween cinematic zoom, relative to existing zoom. 1;1 resets." },
        { eventName: "camera roll", var1Hint: "Game;HUD (degrees)", var2Hint: "duration;ease (e.g. 2b;sineInOut)", info: "Smoothly rotate the game and/or HUD without changing note timing." },
        { eventName: "camera pulse", var1Hint: "Game;HUD;roll (boost;boost;deg)", var2Hint: "duration;ease (e.g. 0.5b;quadOut)", info: "Quick accent that decays to neutral. Example: 0.12;0.04;4." },
        { eventName: "camera sway", var1Hint: "X;Y;roll (amplitudes)", var2Hint: "period;length (e.g. 2b;8b)", info: "Cinematic oscillation with smooth fade in and out." },
        { eventName: "camera reset", var1Hint: "Duration (e.g. 2b)", var2Hint: "Ease (e.g. sineInOut)", info: "Return all cinematic modifiers to neutral. Keeps the regular camera focus." },
		{ eventName: "change noteskin", var1Hint: "Noteskin ID / default / vanilla", var2Hint: "Unused", info: "Changes notes and strums without changing note types" },
        { eventName: "set modifier", var1Hint: "Modifier name", var2Hint: "value;side;lane", info: "Set visual modifier. Side player/opponent/both; lane 0-3 or all." },
        { eventName: "tween modifier", var1Hint: "Modifier name", var2Hint: "value;side;lane;duration;ease", info: "Animate modifier using seconds or beat duration (2b)." },
        { eventName: "clear modifiers", var1Hint: "Side (both/player/opponent)", var2Hint: "Modifier name or blank", info: "Reset all or one modifier on a side." },
        { eventName: "change character", var1Hint: "Target (bf/dad/gf)", var2Hint: "Character name", info: "Changes the character during the song" },
        { eventName: "rain intensity", var1Hint: "Intensity (0-1)", var2Hint: "Time (e.g. 2s / 4b)", info: "Tweens a rain-enabled stage's intensity" },
        { eventName: "rain speed", var1Hint: "Speed (0-10)", var2Hint: "Time; ease (e.g. 1b;quadIn)", info: "Tweens rain speed; duration supports seconds or beats, ease is optional" },
        { eventName: "set dance frequency", var1Hint: "Target (bf/dad/gf)", var2Hint: "Beats (0 = off)", info: "Changes automatic dance frequency without disabling note actions" },
        { eventName: "lightning enabled", var1Hint: "on / off", var2Hint: null, info: "Enables or pauses automatic lightning" },
        { eventName: "lightning strike", var1Hint: null, var2Hint: null, info: "Triggers the stage's existing lightning effect" },
		{ eventName: "screen shake", var1Hint: "Intensity", var2Hint: "Duration (seconds)", info: "Shakes the screen" },
		{ eventName: "flash", var1Hint: "Duration (seconds)", var2Hint: "Color (e.g., 'red', '#FF0000')", info: "Screen flash with specified color" },
		{ eventName: "add camera zoom", var1Hint: "Game Zoom", var2Hint: "HUD Zoom", info: "Adds instant zoom to Game and HUD" },
		{ eventName: "tween hud alpha", var1Hint: "Alpha value (0-1)", var2Hint: "Duration (seconds)", info: "Animates HUD transparency" },
		{ eventName: "set hud alpha", var1Hint: "Alpha value (0-1)", var2Hint: null, info: "Sets HUD transparency" },
		//TODO
	];

	/**
	 * Array of notes showing when each section STARTS in STEPS
	 * Usually rounded up??
	 */
	var curSection:Int = 0;

	public static var lastSection:Int = 0;

	var bpmTxt:FlxText;
    var tempoModeLabel:FlxText;

	var strumLine:FlxSprite;
	var curSong:String = 'Dadbattle';
	var amountSteps:Int = 0;
	var bullshitUI:FlxGroup;

	var highlight:FlxSprite;

	var GRID_SIZE:Int = 48;
    var panelX:Int;
    var panelW:Int;
    var leftW:Int;
    var chartScreenX:Int;
    var chartTop:Int = 138;
    var chartBottom:Int;
    var songLabel:FlxText;
    var sectionLabel:FlxText;
    var leftLaneTitle:FlxText;
    var rightLaneTitle:FlxText;
    var leftLaneCharacter:FlxText;
    var rightLaneCharacter:FlxText;
    var leftLanePanel:FlxSprite;
    var rightLanePanel:FlxSprite;
    var leftLaneBar:FlxSprite;
    var rightLaneBar:FlxSprite;
    var sectionMarkers:Map<String, Array<FlxText>> = new Map();
    var sectionMarkerGroup:FlxTypedGroup<FlxText> = new FlxTypedGroup();
    var transportTime:FlxText;
    var playbackBtn:FlxButton;
    var chartMetrics:FlxText;
    var chartPosition:FlxText;
    var statusTxt:FlxText;
    var timelineCursor:FlxSprite;
    var playheadGlow:FlxSprite;
    var activeTabLine:FlxSprite;
	var gridSnap:Int = 16;

	var dummyArrow:FlxSprite;

	var curRenderedNotes:FlxTypedGroup<FlxSprite>;
	var curRenderedSustains:FlxTypedGroup<FlxSprite>;
	var curRenderedEvents:FlxTypedGroup<Event>;


	var bg:FlxSprite;


	var sectionBGs:FlxTypedGroup<FlxSprite> = new FlxTypedGroup();


	var _song:SwagSong;

	var undoStack:Array<String> = [];
	var redoStack:Array<String> = [];
	var historyLimit:Int = 50;

    var timing:ChartTimeline;
    var syncingUI:Bool = false;
    var autosaveDelay:Float = -1;
    var autosaveEnabled:Bool = true;
    var savedChartSnapshot:String;
    var pendingSaveSnapshot:String;
    // FileReference's native dialog is asynchronous. A missing COMPLETE/CANCEL
    // must not suspend the editor indefinitely (e.g. after a Windows sleep).
    static inline var EXPORT_REFOCUS_GRACE:Float = 2.0;
    var pendingSaveResult:String;
    var pendingSaveError:String;
    var exportLostFocus:Bool = false;
    var exportRecoveryDelay:Float = -1;
    var chartDirty:Bool = false;
    var dirtyCheckDelay:Float = -1;
    var leaving:Bool = false;
    var modalClosing:Bool = false;
    var resumedFromTest:Bool;
    var initialSavedSnapshot:String;
    static var testReturnSnapshot:String;
    static var testReturnBaseline:String;
    static var testReturnFile:ChartFile;
    static var testReturnFromMenu:Bool = false;
    var activeChartFile:ChartFile;
    var openedFromEditorMenu:Bool = false;

    public function new(returnFromTest:Bool = false, ?baseline:String, ?chartFile:ChartFile, fromEditorMenu:Bool = false) {
        super();
        resumedFromTest = returnFromTest;
        initialSavedSnapshot = baseline;
        activeChartFile = chartFile;
        openedFromEditorMenu = fromEditorMenu;
    }

    function markChartChanged():Void {
        chartDirty = true;
        dirtyCheckDelay = 0.25;
    }

    function refreshDirty():Bool {
        chartDirty = savedChartSnapshot != null && snapshotSong() != savedChartSnapshot;
        dirtyCheckDelay = -1;
        return chartDirty;
    }
    var selectionNotes:Array<Array<Dynamic>> = [];
    var selectionEvents:Array<ChartEvent> = [];
    var noteSources:Map<FlxSprite, Array<Dynamic>> = new Map();
    var noteSprites:haxe.ds.ObjectMap<Array<Dynamic>, FlxSprite> = new haxe.ds.ObjectMap();
    var tailSprites:haxe.ds.ObjectMap<Array<Dynamic>, FlxSprite> = new haxe.ds.ObjectMap();
    var holdCaps:haxe.ds.ObjectMap<Array<Dynamic>, FlxSprite> = new haxe.ds.ObjectMap();
    // Musical endpoints cached with the visible sustains, not recomputed each frame.
    var holdEndPositions:haxe.ds.ObjectMap<Array<Dynamic>, Float> = new haxe.ds.ObjectMap();
    var passedNoteShaders:Map<Int, shaders.ChartPassedNoteShader> = new Map();
    var holdCapGroup:FlxTypedGroup<FlxSprite> = new FlxTypedGroup();
    var eventSprites:haxe.ds.ObjectMap<ChartEvent, Event> = new haxe.ds.ObjectMap();
    var renderNotes:Array<{data:Array<Dynamic>, time:Float, endTime:Float}> = [];
    var prefixEnd:Array<Float> = [];
    var renderEvents:Array<ChartEvent> = [];
    var noteArt:ChartNoteArt = new ChartNoteArt();
    var noteArtSkin:game.NoteSkin;
    var noteArtStage:String = "";
    var zoomValues:Array<Int> = [25, 50, 75, 100, 125, 150, 200, 250];
    var zoomIndex:Int = 3;
    var zoomButton:FlxButton;
    var viewportBucket:Int = -99999;
    var gridChunks:Map<String, FlxSprite> = new Map();
    var gridTextures:Map<String, FlxSprite> = new Map();
    var gridStyle:String = "";
    var waveChunks:Map<String, FlxSprite> = new Map();
    var waveformGroup:FlxTypedGroup<FlxSprite> = new FlxTypedGroup();
    var iconCache:Map<String, String> = new Map();
    var headKey:String = "";
    var hoverTime:Float = 0;
    var hoverLane:Int = 0;
    var snapValues:Array<Int> = [4, 8, 12, 16, 24, 32, 48, 64];
    var loopSection:Bool = false;
    var loopIndex:Int = 0;
    var recordMode:Bool = false;
    var muteVocals:Bool = false;
    var muteInst:Bool = false;
    static var hitsoundsEnabled:Bool = false;
    var hitsoundAsset:Sound;
    var hitsoundTrack:ChartHitsoundTrack;
    var hitsoundClock:ChartHitsoundClock = new ChartHitsoundClock();
    var hitsoundChannels:Array<SoundChannel> = [];
    var hitsoundTransform:SoundTransform = new SoundTransform(0.55);
    var hitsoundPlaybackFailed:Bool = false;
    var hitsoundStartTarget:Float = -1;
    var hitsoundStartDeadline:Float = 0;
    var meterNumerator:Int = 4;
    var meterDenominator:Int = 4;
    var meterValue:FlxText;
    var meterDenomButton:FlxButton;
    var statusMessage:String = "";
    var statusTime:Float = 0;
    var toolsInfo:FlxText;
    var timelineBG:FlxSprite;
    var timelineFill:FlxSprite;
    var jumpStepper:FlxUINumericStepper;
    var copyStepper:FlxUINumericStepper;
    var shiftStepper:FlxUINumericStepper;

    var songBpmStepper:FlxUINumericStepper;
    var songSpeedStepper:FlxUINumericStepper;
    var voicesCheck:FlxUICheckBox;
    var playerDrop:FlxUIDropDownMenu;
    var opponentDrop:FlxUIDropDownMenu;
    var snapDrop:FlxUIDropDownMenu;
    var totalNotes:Int = 0;

    function snapshotSong():String {
        return Json.stringify({song: _song});
    }

    function recordUndoState(?clearRedo:Bool = true):Void {
        var snapshot = snapshotSong();
        if (undoStack.length == 0 || undoStack[undoStack.length - 1] != snapshot)
            undoStack.push(snapshot);
        if (undoStack.length > historyLimit) undoStack.shift();
        if (clearRedo) redoStack = [];
        scheduleAutosave();
    }

    function scheduleAutosave():Void {
        markChartChanged();
        if (autosaveEnabled) autosaveDelay = 0.75;
    }

    function restoreSongState(state:String):Void {
        _song = cast Json.parse(state).song;
        normalizeSong();
        clearSelection();
        curSelectedNote = null;
        curSelectedEvents = [];
        tempBpm = _song.bpm;
        rebuildTiming();
        curSection = Std.int(FlxMath.bound(curSection, 0, _song.notes.length - 1));
        loopIndex = curSection;
        syncSongUI();
        changeSection(curSection);
        updateGrid();
        scheduleAutosave();
    }

    function undo():Void {
        var current = snapshotSong();
        while (undoStack.length > 0 && undoStack[undoStack.length - 1] == current) undoStack.pop();
        if (undoStack.length == 0) { showStatus("Nothing to undo"); return; }
        redoStack.push(current);
        restoreSongState(undoStack.pop());
        showStatus("Undo");
    }

    function redo():Void {
        if (redoStack.length == 0) { showStatus("Nothing to redo"); return; }
        recordUndoState(false);
        restoreSongState(redoStack.pop());
        showStatus("Redo");
    }

    function normalizeSong():Void {
        if (!(_song.bpm > 0) || !Math.isFinite(_song.bpm)) _song.bpm = 100;
        if (_song.notes == null) _song.notes = [];
        if (_song.events == null) _song.events = [];
        _song.events = _song.events.filter(function(e) return e != null && e.event != null);
        if (_song.notes.length == 0) addSection();
        for (section in _song.notes) {
            if (Reflect.hasField(section, "sectionBeats")) {
                var beats:Float = Reflect.field(section, "sectionBeats");
                section.lengthInSteps = Std.int(beats * 4);
                Reflect.deleteField(section, "sectionBeats");
            }
            section.lengthInSteps = TimeSignature.sectionLength(section);
            if (Reflect.hasField(section, "timeSignature") && TimeSignature.read(section) == null)
                Reflect.deleteField(section, "timeSignature");
            if (!(section.bpm > 0) || !Math.isFinite(section.bpm)) section.bpm = _song.bpm;
            if (section.sectionNotes == null) section.sectionNotes = [];
            for (note in section.sectionNotes) {
                note[2] = holdLength(cast note);
            }
        }
    }

    function rebuildTiming():Void {
        timing = new ChartTimeline(_song.bpm, _song.notes, _song.tempoAutomation);
        Conductor.mapBPMChanges(_song);
        clearGridChunks();
        viewportBucket = -99999;
        if (timing.tempo != null) Conductor.syncTempo(FlxG.sound.music == null ? 0 : FlxG.sound.music.time);
        else Conductor.changeBPM(15000.0 / timing.stepMs(curSection));
    }

    function showStatus(message:String):Void {
        statusMessage = message;
        statusTime = 3;
    }

	var typingShit:FlxInputText;
	/*
	 * WILL BE THE CURRENT / LAST PLACED NOTE
	**/
	var curSelectedNote:Array<Dynamic>;
	var curSelectedEvents:Array<ChartEvent> = [];

	var curEditingEventIndex:Int = 0;

	var tempBpm:Float = 0;

	var vocals:FlxSound;

	var leftIcon:HealthIcon;
	var rightIcon:HealthIcon;

    var selectionBox:FlxSprite;
    var startMousePos:FlxPoint = new FlxPoint();
    var isSelecting:Bool = false;


	var oldSelectionData:Array<{time:Float, data:Int}> = [];
	var selectShader:SelectionShader = new SelectionShader();
	var copyBuffer:Array<Array<Dynamic>> = [];


    var copyBufferEvents:Array<Array<Dynamic>> = [];


    var showWaveform:Bool = false;
    var waveSource:String = "Voices";
    var waveRenderKey:String = "";
    var audioSong:String = "";
    var waveStatus:FlxText;
    var waveSourceButton:FlxButton;
    var audioWaveforms:Map<String, ChartAudioWaveform> = new Map();

	override function create()
	{
		curSection = lastSection;
        game.NoteSkin.beginSession();

		bg = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, ChartEditorTheme.BG);
        bg.scrollFactor.set(0, 0);
        add(bg);

        panelW = Std.int(Math.max(452, Math.min(504, FlxG.width * 0.39)));
        panelX = FlxG.width - panelW - 18;
        leftW = Std.int(Math.max(190, Math.min(268, panelX - GRID_SIZE * 9 - 52)));
        var areaLeft = 18 + leftW + 8;
        var areaRight = panelX - 8;
        chartScreenX = Std.int((areaLeft + areaRight - GRID_SIZE * 9) / 2) + GRID_SIZE;
        chartBottom = FlxG.height - 38;

        add(sectionBGs);
        add(waveformGroup);
        add(sectionMarkerGroup);

		leftIcon = new HealthIcon('bf');
		rightIcon = new HealthIcon('dad');
		leftIcon.scrollFactor.set();
        rightIcon.scrollFactor.set();

		leftIcon.setGraphicSize(32, 32);
        leftIcon.updateHitbox();
        rightIcon.setGraphicSize(32, 32);
        rightIcon.updateHitbox();

		leftIcon.setPosition(chartScreenX + 5, 86);
		rightIcon.setPosition(chartScreenX + GRID_SIZE * 4 + 5, 86);

        curRenderedNotes = new FlxTypedGroup<FlxSprite>();
		curRenderedEvents = new FlxTypedGroup<Event>();
		curRenderedSustains = new FlxTypedGroup<FlxSprite>();

        if (resumedFromTest && testReturnSnapshot != null) {
            _song = cast Json.parse(testReturnSnapshot).song;
            initialSavedSnapshot = testReturnBaseline;
            activeChartFile = testReturnFile;
            openedFromEditorMenu = testReturnFromMenu;
        } else if (PlayState.SONG != null)
            _song = cast Json.parse(Json.stringify(PlayState.SONG));
		else
		{
			_song = {
				song: 'Test',
				notes: [],
				events: [],
				bpm: 150,
				needsVoices: true,
				player1: 'bf',
				player2: 'dad',
				speed: 1,
				validScore: false
			};
		}

        testReturnSnapshot = null;
        testReturnBaseline = null;
        testReturnFile = null;
        testReturnFromMenu = false;
        normalizeSong();
        Logger.info("Chart opened: " + _song.song + " | BPM=" + _song.bpm + " | sections=" + _song.notes.length);
        curSection = Std.int(FlxMath.bound(lastSection, 0, _song.notes.length - 1));
        FlxG.mouse.visible = true;
        FlxG.save.bind('funkin', 'ninjamuffin99');
        tempBpm = _song.bpm;
        rebuildTiming();
        loadSong(_song.song);
        updateGrid();

        // The camera follows the playhead only; its horizontal center leaves room
        // for the fixed inspector and transport panels.
        playheadGlow = new FlxSprite(-GRID_SIZE, 50).makeGraphic(GRID_SIZE * 9, 8, ChartEditorTheme.ACCENT);
        playheadGlow.alpha = 0.14;
        add(playheadGlow);
        strumLine = new FlxSprite(-GRID_SIZE, 50).makeGraphic(GRID_SIZE * 9, 2, ChartEditorTheme.ACCENT);
        add(strumLine);

        dummyArrow = new FlxSprite().makeGraphic(GRID_SIZE, GRID_SIZE, ChartEditorTheme.ACCENT);
        dummyArrow.visible = false;
        add(dummyArrow);

		var tabs = [
			{name: "Song", label: 'Song'},
			{name: "Section", label: 'Section'},
			{name: "Note", label: 'Note'},
			{name: "Events", label: 'Events'},
            {name: "Tools", label: "Tools"}
		];

        UI_box = new FlxUITabMenu(null, tabs, true);
        UI_box.resize(panelW, chartBottom - 84);
        UI_box.x = panelX;
        UI_box.y = 84;
        ChartEditorTheme.skinMenu(UI_box, ["Song", "Section", "Note", "Events", "Tools"]);
        UI_box.scrollFactor.set();
        add(UI_box);

		addSongUI();
		addSectionUI();
		addNoteUI();
		addEventsUI();
        addToolsUI();
        updateHeads();
        changeSection(curSection);

		add(curRenderedSustains);
        add(holdCapGroup);
		add(curRenderedNotes);

		add(curRenderedEvents);


		add(leftIcon);
		add(rightIcon);

        selectionBox = new FlxSprite().makeGraphic(1, 1, ChartEditorTheme.ACCENT);
        selectionBox.color = 0xFF6CB8FF;
        selectionBox.alpha = 0.16;
        selectionBox.visible = false;
        add(selectionBox);

        // All fixed chrome draws over the scrolling chart.
        remove(UI_box, true);
        addTransportUI();
        add(UI_box);
        remove(leftIcon, true);
        remove(rightIcon, true);
        add(leftIcon);
        add(rightIcon);
        activeTabLine = fixedSprite(ChartEditorTheme.box(panelX, UI_box.y + 20, 1, 2, ChartEditorTheme.ACCENT, 0));
        activeTabLine.origin.set(0, 0);
        updateHeads();
        savedChartSnapshot = initialSavedSnapshot != null ? initialSavedSnapshot : snapshotSong();
        refreshDirty();
        updateInterface();
        super.create();
	}

	var eventDropDown:FlxUIDropDownMenu;
	var eventVar1:FlxUIInputText;
	var eventVar2:FlxUIInputText;
	var loadCurEvent:Void -> Void;

	function addEventsUI():Void {
		var tab_events = new FlxUI(null, UI_box);
		tab_events.name = 'Events';

		var events:Array<EventListData> = [];
		var eventNames:Array<String> = [];

		for (array in validEvents) {
			if (array != null) {
				events.push(array);
				eventNames.push(array.eventName);
			}
		}

		var eventFiles=system.AssetCatalog.modFiles("data/events",["json"],true)
            .concat(system.AssetCatalog.baseFiles("data/events",["json"],true));
        var seenFiles:Map<String,Bool>=new Map();
        for (file in eventFiles) {
            if (seenFiles.exists(file.relative)) continue;
            seenFiles.set(file.relative,true);
            try {
                var parsedData:Dynamic=haxe.Json.parse(system.AssetCatalog.readText(file.path));
                var eventArray:Array<Dynamic>;
                if (Std.isOfType(parsedData, Array)) {
                    eventArray=cast parsedData;
                } else {
                    eventArray=[parsedData];
                }
                for (event in eventArray) {
                    var name:Dynamic=Reflect.field(event,"eventName");
                    if (!Std.isOfType(name,String) || name=="") continue;
                    var eventData:EventListData={
                        eventName:cast name,
                        var1Hint:Reflect.field(event,"var1Hint"),
                        var2Hint:Reflect.field(event,"var2Hint"),
                        info:Reflect.field(event,"info")
                    };
                    events.push(eventData);
                    eventNames.push(eventData.eventName);
                }
            } catch (e:Dynamic) {Logger.warn("Chart editor event "+file.path+": "+e);}
        }

        var half = Std.int((panelW - 44) / 2);
        eventVar1 = ChartEditorTheme.input(16, 136, panelW - 32);
        var eventVar1InfoText = ChartEditorTheme.caption(16, 115, panelW - 32, "VALUE 1");

        eventVar2 = ChartEditorTheme.input(16, 209, panelW - 32);
        var eventVar2InfoText = ChartEditorTheme.caption(16, 188, panelW - 32, "VALUE 2");

        var eventInstructionText = ChartEditorTheme.text(16, 378, panelW - 32,
            "Select an event type, then click the event lane to place it. Right-click a marker to edit its values.", 13, ChartEditorTheme.MUTED);

        eventDropDown = ChartEditorTheme.dropdown(16, 68, panelW - 32, eventNames, function(id:String) {
            var index = Std.parseInt(id);
            if (index != null && index >= 0 && index < events.length) {
                var ev = events[index];
                eventVar1InfoText.text = ev.var1Hint == null ? "VALUE 1" : ev.var1Hint;
                eventVar2InfoText.text = ev.var2Hint == null ? "VALUE 2" : ev.var2Hint;
                eventInstructionText.text = ev.info == null ? "" : ev.info;
            }
        });
        if (eventNames.length > 0) eventDropDown.selectedLabel = eventNames[0];

		var saveButton:FlxButton = ChartEditorTheme.button(16, 263, half, 34, "Update Event", function() {
			if (curSelectedEvents.length > 0) {
				recordUndoState();
				var selected = curSelectedEvents[curEditingEventIndex];
				selected.event = eventDropDown.selectedLabel;
				selected.variable1 = eventVar1.text;
				selected.variable2 = eventVar2.text;
                updateGrid();
                showStatus("Event updated");
            }
        }, "primary");

		var addNewEventButton = ChartEditorTheme.button(28 + half, 263, half, 34, "Add Event", function() {
            recordUndoState();
            var noteStrum:Float = (curSelectedEvents.length > 0) 
                ? curSelectedEvents[curEditingEventIndex].strumtime 
                : snappedPlayhead();

            ensureSections(noteStrum);
            var newEvent:ChartEvent = {
                strumtime: noteStrum,
                event: eventDropDown.selectedLabel,
                variable1: eventVar1.text,
                variable2: eventVar2.text
            };

            if (_song.events == null) _song.events = [];
            _song.events.push(newEvent);

            _song.events.sort(function(a, b) return Reflect.compare(a.strumtime, b.strumtime));

            curSelectedEvents = _song.events.filter(function(e) return Math.abs(e.strumtime - noteStrum) < 2);
            curEditingEventIndex = curSelectedEvents.length - 1;
            selectionEvents = [newEvent];
            selectionNotes = [];
            curSelectedNote = null;

            updateGrid();
			loadCurEvent();
		});

		var nextEventButton = ChartEditorTheme.button(16, 310, half, 34, "Next Event", function() {
			if (curSelectedEvents.length > 1) {
				curEditingEventIndex = (curEditingEventIndex + 1) % curSelectedEvents.length;
				loadCurEvent();
			}
		});

		var removeEventButton = ChartEditorTheme.button(28 + half, 310, half, 34, "Remove Event", function() {
			if (curSelectedEvents.length > 0) {
                recordUndoState();
                var selected = curSelectedEvents[curEditingEventIndex];
                _song.events.remove(selected);

                curSelectedEvents = _song.events.filter(function(e) return Math.abs(e.strumtime - selected.strumtime) < 2);

                if (curSelectedEvents.length > 0) {
                    curEditingEventIndex = curEditingEventIndex % curSelectedEvents.length;
                } else {
                    curEditingEventIndex = 0;
                }

                updateGrid();
                loadCurEvent();
            }
        }, "danger");

        loadCurEvent = function() {
            syncingEventFields = true;
			if (curSelectedEvents.length > 0) {
				var selected = curSelectedEvents[curEditingEventIndex];
				eventDropDown.selectedLabel = selected.event;
                if (eventNames.indexOf(selected.event) < 0) {
                    // Unknown mod events retain their identifier and values when opened.
                    eventNames.push(selected.event);
                    events.push({eventName: selected.event, info: "Custom event"});
                    eventDropDown.setData(FlxUIDropDownMenu.makeStrIdLabelArray(eventNames, true));
                    ChartEditorTheme.skinDropdown(eventDropDown);
                    eventDropDown.selectedLabel = selected.event;
                }

				eventVar1.text = selected.variable1 == null ? "" : selected.variable1;
                eventVar2.text = selected.variable2 == null ? "" : selected.variable2;

				for (event in events) {
					if (event != null && event.eventName.toLowerCase() == selected.event.toLowerCase()) {
						eventVar1InfoText.text = event.var1Hint == null ? "" : event.var1Hint;
                        eventVar2InfoText.text = event.var2Hint == null ? "" : event.var2Hint;
                        eventInstructionText.text = event.info == null ? "" : event.info;
						break;
					}
				}
			}
            syncingEventFields = false;
		}

        tab_events.add(ChartEditorTheme.heading(16, 14, panelW - 32, "Event properties"));
        tab_events.add(ChartEditorTheme.caption(16, 48, panelW - 32, "EVENT TYPE"));
        tab_events.add(ChartEditorTheme.caption(16, 355, panelW - 32, "DESCRIPTION"));
        tab_events.add(eventVar1);
		tab_events.add(eventVar2);
		tab_events.add(eventVar1InfoText);
		tab_events.add(eventVar2InfoText);
		tab_events.add(eventInstructionText);
		tab_events.add(saveButton);
		tab_events.add(addNewEventButton);
		tab_events.add(nextEventButton);
		tab_events.add(removeEventButton);
		tab_events.add(eventDropDown);

		UI_box.addGroup(tab_events);
		UI_box.scrollFactor.set();
	}

    var stageInput:FlxUIInputText;
	var gfInput:FlxUIInputText;
    var noteSkinInput:FlxUIInputText;
    var noteSkinRefreshPending:Bool = false;
    var syncingEventFields:Bool = false;

    function addSongUI():Void
    {
        var tab = new FlxUI(null, UI_box);
        tab.name = "Song";
        var half = Std.int((panelW - 44) / 2);
        tab.add(ChartEditorTheme.heading(16, 14, panelW - 32, "Song properties"));
        tab.add(ChartEditorTheme.caption(16, 48, panelW - 32, "SONG NAME"));
        var UI_songTitle = ChartEditorTheme.input(16, 68, panelW - 32, _song.song);
        typingShit = UI_songTitle;
        tab.add(UI_songTitle);

        var check_voices = ChartEditorTheme.check(16, 108, "Has voice track", 200);
        check_voices.checked = _song.needsVoices;
        voicesCheck = check_voices;
        check_voices.callback = function() {
            if (syncingUI || _song.needsVoices == check_voices.checked) return;
            recordUndoState();
            _song.needsVoices = check_voices.checked;
            if (!_song.needsVoices && vocals != null) vocals.pause();
            if (_song.needsVoices && vocals != null && vocals.length > 0) {
                vocals.time = FlxG.sound.music.time;
                if (FlxG.sound.music.playing) vocals.play();
            }
            updateGrid();
        };
        tab.add(check_voices);

        tab.add(ChartEditorTheme.caption(16, 150, half, "BASE BPM"));
        tab.add(ChartEditorTheme.caption(28 + half, 150, half, "SCROLL SPEED"));
        songBpmStepper = ChartEditorTheme.stepper(16, 172, 1, _song.bpm, 1, 339);
        songBpmStepper.name = "song_bpm";
        songSpeedStepper = ChartEditorTheme.stepper(28 + half, 172, 0.1, _song.speed, 0.1, 10, 1);
        songSpeedStepper.name = "song_speed";
        tab.add(songBpmStepper);
        tab.add(songSpeedStepper);

		var tempMap:Map<String,Bool>=new Map();
        var characters:Array<String>=[];
        try {
            for (name in CoolUtil.coolTextFile(Paths.txt("characterList"))) if (name!="" && !tempMap.exists(name)) {
                characters.push(name);
                tempMap.set(name,true);
            }
        } catch (_:Dynamic) {}
        var characterFiles=system.AssetCatalog.modFiles("data/characters",["json","txt"],true)
            .concat(system.AssetCatalog.baseFiles("data/characters",["json","txt"],true));
        for (entry in characterFiles) {
            var ext=haxe.io.Path.extension(entry.relative);
            var id=entry.relative.substr(0,entry.relative.length-ext.length-1);
            if (id=="github-moment" || id.endsWith("-dead") || tempMap.exists(id)) continue;
            tempMap.set(id,true);
            characters.push(id);
        }

        if (characters.length == 0) characters = [_song.player1, _song.player2];
        tab.add(ChartEditorTheme.caption(16, 222, half, "PLAYER"));
        tab.add(ChartEditorTheme.caption(28 + half, 222, half, "OPPONENT"));
        playerDrop = ChartEditorTheme.dropdown(16, 242, half, characters, function(id:String) {
            if (syncingUI) return;
            recordUndoState();
            _song.player1 = characters[Std.parseInt(id)];
            updateHeads();
        });
        playerDrop.selectedLabel = _song.player1;
        opponentDrop = ChartEditorTheme.dropdown(28 + half, 242, half, characters, function(id:String) {
            if (syncingUI) return;
            recordUndoState();
            _song.player2 = characters[Std.parseInt(id)];
            updateHeads();
        });
        opponentDrop.selectedLabel = _song.player2;

        var metaWidth = Std.int((panelW - 56) / 3);
        tab.add(ChartEditorTheme.caption(16, 295, metaWidth, "STAGE"));
        tab.add(ChartEditorTheme.caption(28 + metaWidth, 295, metaWidth, "GF VERSION"));
        tab.add(ChartEditorTheme.caption(40 + metaWidth * 2, 295, metaWidth, "NOTESKIN"));
        stageInput = ChartEditorTheme.input(16, 316, metaWidth, _song.stage == null ? "" : _song.stage);
        gfInput = ChartEditorTheme.input(28 + metaWidth, 316, metaWidth, _song.gfVersion == null ? "" : _song.gfVersion);
        noteSkinInput = ChartEditorTheme.input(40 + metaWidth * 2, 316, metaWidth, _song.noteSkin == null ? "" : _song.noteSkin);
        tab.add(stageInput);
        tab.add(gfInput);
        tab.add(noteSkinInput);

        tab.add(ChartEditorTheme.caption(16, 366, panelW - 32, "AUDIO PREVIEW"));
        var check_mute_inst = ChartEditorTheme.check(16, 389, "Mute instrumental", 200);
        check_mute_inst.checked = muteInst;
        check_mute_inst.callback = function() {
            muteInst = check_mute_inst.checked;
            FlxG.sound.music.volume = muteInst ? 0 : 0.6;
        };
        tab.add(check_mute_inst);
        var check_hitsounds = ChartEditorTheme.check(panelW - 162, 389, "Hitsounds", 146);
        check_hitsounds.checked = hitsoundsEnabled;
        check_hitsounds.callback = function() {
            hitsoundsEnabled = check_hitsounds.checked;
            if (hitsoundsEnabled && !prepareHitsound()) {
                hitsoundsEnabled = false;
                check_hitsounds.checked = false;
            }
            resetHitsoundClock(FlxG.sound.music.time, FlxG.sound.music.playing);
        };
        tab.add(check_hitsounds);
        if (hitsoundsEnabled && !prepareHitsound()) {
            hitsoundsEnabled = false;
            check_hitsounds.checked = false;
        }
        var check_waveform = ChartEditorTheme.check(16, 421, "Show waveform", 250);
        check_waveform.checked = showWaveform;
        check_waveform.callback = function() {
            showWaveform = check_waveform.checked;
            updateWaveformProgress();
            positionViewport(FlxG.sound.music.time);
        };
        tab.add(check_waveform);
        waveSourceButton = ChartEditorTheme.button(panelW - 142, 415, 126, 28,
            "Vocals", function() {
                waveSource = waveSource == "Voices" ? "Inst" : "Voices";
                waveSourceButton.label.text = waveSource == "Voices" ? "Vocals" : "Instrumental";
                updateWaveformProgress();
                positionViewport(FlxG.sound.music.time);
            });
        tab.add(waveSourceButton);
        waveStatus = ChartEditorTheme.caption(16, 445, panelW - 32, "");
        tab.add(waveStatus);

        var w = Std.int((panelW - 48) / 3);
        tab.add(ChartEditorTheme.button(16, 467, w, 32, "Reload Audio", function() {
            loadSong(_song.song);
            changeSection(curSection);
            updateGrid();
        }));
        tab.add(ChartEditorTheme.button(24 + w, 467, w, 32, "Reload JSON", function() loadJson(_song.song.toLowerCase())));
        tab.add(ChartEditorTheme.button(32 + 2 * w, 467, w, 32, "Load Autosave", loadAutosave));
        tab.add(ChartEditorTheme.button(16, 512, panelW - 32, 32, "Tempo automation...", openTempoAutomation, "primary"));
        // Dropdowns paint last so open choices remain visible over form rows.
        tab.add(playerDrop);
        tab.add(opponentDrop);

        UI_box.addGroup(tab);
        UI_box.scrollFactor.set();
        FlxG.camera.follow(null);
    }

	var stepperLength:FlxUINumericStepper;
	var check_mustHitSection:FlxUICheckBox;
	var check_changeBPM:FlxUICheckBox;
	var stepperSectionBPM:FlxUINumericStepper;
	var check_altAnim:FlxUICheckBox;

    function addSectionUI():Void {
        var tab = new FlxUI(null, UI_box);
        tab.name = "Section";
        var half = Std.int((panelW - 44) / 2);
        tab.add(ChartEditorTheme.heading(16, 14, panelW - 32, "Section properties"));
        tab.add(ChartEditorTheme.caption(16, 52, half, "LENGTH (STEPS)"));
        tab.add(ChartEditorTheme.caption(28 + half, 52, half, "SECTION BPM"));
        stepperLength = ChartEditorTheme.stepper(16, 74, 1, 16, 1, 999);
        stepperLength.name = "section_length";
        stepperSectionBPM = ChartEditorTheme.stepper(28 + half, 74, 1, Conductor.bpm, 1, 999);
        stepperSectionBPM.name = "section_bpm";
        tab.add(stepperLength);
        tab.add(stepperSectionBPM);

        check_mustHitSection = ChartEditorTheme.check(16, 126, "Must hit section", 225);
        check_mustHitSection.name = "check_mustHit";
        check_changeBPM = ChartEditorTheme.check(16, 160, "Change BPM at section start", 300);
        check_changeBPM.name = "check_changeBPM";
        check_altAnim = ChartEditorTheme.check(16, 194, "Alternative animation", 250);
        check_altAnim.name = "check_altAnim";
        tab.add(check_mustHitSection);
        tab.add(check_changeBPM);
        tab.add(check_altAnim);

        tab.add(ChartEditorTheme.caption(16, 226, panelW - 32, "TIME SIGNATURE / ONE BAR"));
        tab.add(ChartEditorTheme.button(16, 246, 34, 28, "-", function() {
            meterNumerator = Std.int(Math.max(1, meterNumerator - 1));
            updateMeterDraft();
        }));
        meterValue = ChartEditorTheme.text(56, 249, 86, "4/4", 18, ChartEditorTheme.ACCENT, "center");
        tab.add(meterValue);
        tab.add(ChartEditorTheme.button(148, 246, 34, 28, "+", function() {
            meterNumerator = Std.int(Math.min(32, meterNumerator + 1));
            updateMeterDraft();
        }));
        meterDenomButton = ChartEditorTheme.button(194, 246, panelW - 210, 28, "Denominator: 4", function() {
            var choices = TimeSignature.denominators;
            meterDenominator = choices[(choices.indexOf(meterDenominator) + 1) % choices.length];
            updateMeterDraft();
        });
        tab.add(meterDenomButton);
        tab.add(ChartEditorTheme.button(16, 282, half, 28, "Apply section", function() applyMeter(false), "primary"));
        tab.add(ChartEditorTheme.button(28 + half, 282, half, 28, "Apply onward", function() applyMeter(true)));

        tab.add(ChartEditorTheme.heading(16, 330, panelW - 32, "Section actions"));
        tab.add(ChartEditorTheme.caption(16, 361, panelW - 32, "COPY FROM N SECTIONS BACK"));
        copyStepper = ChartEditorTheme.stepper(16, 382, 1, 1, 1, 999);
        tab.add(copyStepper);
        tab.add(ChartEditorTheme.button(28 + half, 379, half, 34, "Copy Section", function() copySection(Std.int(copyStepper.value)), "primary"));
        tab.add(ChartEditorTheme.button(16, 426, panelW - 32, 34, "Swap Sides", function() {
            recordUndoState();
            for (note in _song.notes[curSection].sectionNotes) note[1] = (note[1] + 4) % 8;
            updateGrid();
        }));
        tab.add(ChartEditorTheme.button(16, 472, half, 34, "Clear Section", clearSection, "danger"));
        tab.add(ChartEditorTheme.button(28 + half, 472, half, 34, "Clear Song", clearSong, "danger"));
        tab.add(ChartEditorTheme.caption(16, 518, panelW - 32, "Ctrl+Z restores edits."));
        UI_box.addGroup(tab);
    }

    function updateMeterDraft():Void {
        if (meterValue != null) meterValue.text = meterNumerator + "/" + meterDenominator;
        if (meterDenomButton != null) meterDenomButton.label.text = "Denominator: " + meterDenominator;
    }

    function applyMeter(onward:Bool):Void {
        var meter:system.TimeSignature.MeterData = {numerator: meterNumerator, denominator: meterDenominator};
        var length = TimeSignature.barSteps(meter);
        var end = onward ? _song.notes.length : curSection + 1;
        var changed = false;
        for (i in curSection...end) {
            var sec = _song.notes[i];
            var old = TimeSignature.read(sec);
            if (old == null || old.numerator != meter.numerator || old.denominator != meter.denominator || sec.lengthInSteps != length) {
                changed = true;
                break;
            }
        }
        if (!changed) return;
        recordUndoState();
        for (i in curSection...end) {
            var sec = _song.notes[i];
            sec.timeSignature = {numerator: meter.numerator, denominator: meter.denominator};
            sec.lengthInSteps = length;
        }
        refreshTimingEdit();
        showStatus("Time signature " + TimeSignature.label(meter) + " / " + length + " steps per bar");
    }

    var sustainInput:FlxUIInputText;
    var sustainInfo:FlxText;
    var brushSustain:Float = 0;
    var holdEditSession:Bool = false;
    var enterUsedByHold:Bool = false;
	var inputNoteType:FlxUIInputText;

    function addNoteUI():Void {
        var tab = new FlxUI(null, UI_box);
        tab.name = "Note";
        var half = Std.int((panelW - 44) / 2);
        tab.add(ChartEditorTheme.heading(16, 14, panelW - 32, "Note properties"));
        tab.add(ChartEditorTheme.caption(16, 54, panelW - 32, "SUSTAIN LENGTH (MS)"));
        sustainInput = ChartEditorTheme.input(16, 76, half, "0");
        sustainInput.name = "note_sustain_ms";
        sustainInput.customFilterPattern = ~/[^0-9.,]/g;
        sustainInput.focusGained = function() holdEditSession = false;
        sustainInput.focusLost = function() {
            holdEditSession = false;
            syncHoldInput();
        };
        tab.add(sustainInput);
        tab.add(ChartEditorTheme.button(28 + half, 73, half, 34, "Apply Hold", function() applyNoteProperties(true), "primary"));
        var third = Std.int((panelW - 48) / 3);
        tab.add(ChartEditorTheme.button(16, 111, third, 31, "- Step", function() changeNoteSustain(-1)));
        tab.add(ChartEditorTheme.button(24 + third, 111, third, 31, "+ Step", function() changeNoteSustain(1)));
        tab.add(ChartEditorTheme.button(32 + third * 2, 111, third, 31, "Clear Hold", function() setHoldValue(0)));
        sustainInfo = ChartEditorTheme.caption(16, 151, panelW - 32, "Place a new note with this hold length");
        tab.add(sustainInfo);

        tab.add(ChartEditorTheme.caption(16, 198, panelW - 32, "NOTE TYPE"));
        inputNoteType = ChartEditorTheme.input(16, 220, panelW - 32);
        inputNoteType.name = "note_type";
        tab.add(inputNoteType);
        tab.add(ChartEditorTheme.button(16, 260, panelW - 32, 34, "Apply Type to Selection", function() applyNoteProperties(false), "primary"));
        tab.add(ChartEditorTheme.caption(16, 307, panelW - 32, "The entered type also applies to newly placed notes."));
        tab.add(ChartEditorTheme.heading(16, 359, panelW - 32, "Editing notes"));
        tab.add(ChartEditorTheme.text(16, 396, panelW - 32,
            "Right click / Ctrl+click: select note
Shift+drag: select group
Q / E: shorten / extend hold
Type milliseconds for a live hold edit
Alt+click: place without snap", 13, ChartEditorTheme.MUTED));
        UI_box.addGroup(tab);
    }

    function loadSong(daSong:String):Void
    {
        Logger.debug("Preparing chart audio: " + daSong);
        resetHitsoundClock(0, false);
        resetAudioWaveforms();
        audioSong = daSong;
        if (FlxG.sound.music != null) FlxG.sound.music.stop();
        if (vocals != null) {
            vocals.stop();
            FlxG.sound.list.remove(vocals, true);
            vocals.destroy();
        }
        FlxG.sound.playMusic(Paths.inst(daSong), muteInst ? 0 : 0.6);
        vocals = new FlxSound();
        var voiceAsset:Dynamic = Paths.voices(daSong);
        try {
            if (!Std.isOfType(voiceAsset, String) || openfl.Assets.exists(cast voiceAsset))
                vocals.loadEmbedded(voiceAsset);
        } catch (e:Dynamic) {
            Logger.warn("Chart editor: voices unavailable: " + e);
        }
        vocals.volume = muteVocals ? 0 : 1;
        FlxG.sound.list.add(vocals);
        FlxG.sound.music.pause();
        vocals.pause();
        Logger.success("Chart audio ready: " + daSong + " (" + Std.int(FlxG.sound.music.length) + " ms)");
        refreshHitsoundTrack();
        clearGridChunks();
        FlxG.sound.music.onComplete = function() {
            if (loopSection && loopIndex < _song.notes.length) {
                seek(timing.start(loopIndex), false);
                togglePlayback(true);
            } else {
                seek(0);
            }
        };
    }

    function prepareHitsound():Bool {
        hitsoundPlaybackFailed = false;
        if (hitsoundAsset != null) {
            refreshHitsoundTrack();
            return true;
        }
        try {
            // Use the provided shared asset even if an old preload copy exists.
            var path = Paths.sound("chartHitsound");
            var shared = Paths.sound("chartHitsound", "shared");
            if (openfl.utils.Assets.exists(shared)) path = shared;
            hitsoundAsset = openfl.utils.Assets.getSound(path);
            if (hitsoundAsset != null) {
                hitsoundTrack = new ChartHitsoundTrack(path);
                refreshHitsoundTrack();
            }
        } catch (e:Dynamic) {
            Logger.warn("Chart editor: cannot load chartHitsound: " + e);
        }
        if (hitsoundAsset == null) showStatus("Hitsound asset missing (assets/shared/sounds/chartHitsound)");
        return hitsoundAsset != null;
    }

    function refreshHitsoundTrack():Void {
        if (hitsoundTrack == null || !hitsoundTrack.available || FlxG.sound.music == null) return;
        var times:Array<Float> = [];
        for (note in renderNotes) {
            if (times.length == 0 || times[times.length - 1] != note.time)
                times.push(note.time);
        }
        hitsoundTrack.setNotes(times, FlxG.sound.music.length);
    }

    function stopHitsoundChannels():Void {
        for (channel in hitsoundChannels) if (channel != null) {
            try { channel.stop(); } catch (_:Dynamic) {}
        }
        hitsoundChannels = [];
    }

    function resetHitsoundClock(time:Float, playing:Bool, includeStart:Bool = false):Void {
        stopHitsoundChannels();
        if (hitsoundTrack != null) hitsoundTrack.stop();
        hitsoundClock.reset(time, playing, includeStart);
        hitsoundStartTarget = playing && time > 50 ? time : -1;
        hitsoundStartDeadline = haxe.Timer.stamp() + 0.35;
    }

    function playHitsound():Void {
        if (hitsoundAsset == null || hitsoundPlaybackFailed || FlxG.sound.muted || FlxG.sound.volume <= 0) return;
        try {
            // Play the already loaded Sound directly. No FlxSound creation,
            // repeated loadEmbedded or global sound-list recycling on a tick.
            if (hitsoundChannels.length >= 4) {
                var old = hitsoundChannels.shift();
                if (old != null) {
                    try { old.stop(); } catch (_:Dynamic) {}
                }
            }
            hitsoundTransform.volume = FlxG.sound.volume * 0.55;
            var channel = hitsoundAsset.play(0, 0, hitsoundTransform);
            if (channel != null) hitsoundChannels.push(channel);
        } catch (e:Dynamic) {
            hitsoundPlaybackFailed = true;
            Logger.warn("Chart editor: cannot play hitsound: " + e);
        }
    }

    function hasHitsoundBetween(from:Float, to:Float):Bool {
        if (to <= from) return false;
        var lo = 0;
        var hi = renderNotes.length;
        while (lo < hi) {
            var mid = (lo + hi) >> 1;
            if (renderNotes[mid].time <= from) lo = mid + 1; else hi = mid;
        }
        return lo < renderNotes.length && renderNotes[lo].time <= to;
    }

    // Native playback uses a pre-mixed sample-accurate click track. The
    // lightweight window scheduler is retained only while preparing a new
    // track or on platforms/charts where native PCM is unavailable.
    function updateHitsounds(time:Float):Void {
        var music = FlxG.sound.music;
        if (hitsoundsEnabled && hitsoundTrack != null) hitsoundTrack.pump();
        if (!hitsoundsEnabled || hitsoundAsset == null || music == null || !music.playing) {
            if (hitsoundClock.active) stopHitsoundChannels();
            if (hitsoundTrack != null) hitsoundTrack.stop();
            hitsoundClock.reset(time, false);
            return;
        }
        if (hitsoundStartTarget >= 0) {
            // Wait briefly for the backend to report the intended seek point.
            // A temporary zero must not start a second audio track at the intro.
            if (Math.abs(time - hitsoundStartTarget) > 50 && haxe.Timer.stamp() < hitsoundStartDeadline)
                return;
            hitsoundStartTarget = -1;
        }
        if ((FlxG.sound.muted || FlxG.sound.volume <= 0) && hitsoundChannels.length > 0) stopHitsoundChannels();
        var limit:Float = music.length;
        if (loopSection && timing != null && loopIndex >= 0 && loopIndex < timing.count)
            limit = Math.min(limit, timing.end(loopIndex) - 0.001);
        // Avoid replaying an already-cued early fallback note when the mix
        // becomes available during transport. Switch at the next tiny gap.
        var earlyFallback = hitsoundChannels.length > 0
            && hasHitsoundBetween(time - 0.001, hitsoundClock.to);
        if (hitsoundTrack != null && hitsoundTrack.ready && !earlyFallback) {
            if (hitsoundChannels.length > 0) stopHitsoundChannels();
            if (hitsoundTrack.sync(time, limit)) {
                hitsoundClock.reset(time, true);
                return;
            }
        }
        if (!hitsoundClock.advance(time, true, limit)) return;
        if (hasHitsoundBetween(hitsoundClock.from, hitsoundClock.to)) playHitsound();
    }

    function togglePlayback(?force:Bool):Void {
        var play:Bool = force == null ? !FlxG.sound.music.playing : force;
        resetHitsoundClock(FlxG.sound.music.time, play, play);
        if (play) {
            if (loopSection) loopIndex = curSection;
            if (vocals.length > 0) vocals.time = FlxG.sound.music.time;
            FlxG.sound.music.play();
            if (_song.needsVoices && vocals.length > 0) vocals.play();
            // Cue a note right at the start without waiting for another frame.
            updateHitsounds(FlxG.sound.music.time);
        } else {
            FlxG.sound.music.pause();
            vocals.pause();
        }
    }

    function audioLimit():Float {
        return Math.max(0, FlxG.sound.music.length - 1);
    }

    function seek(time:Float, pause:Bool = true):Void {
        if (pause) togglePlayback(false);
        var pos = FlxMath.bound(time, 0, audioLimit());
        FlxG.sound.music.time = pos;
        resetHitsoundClock(pos, FlxG.sound.music.playing);
        if (vocals.length > 0) vocals.time = pos;
        ensureSections(pos);
        var section = timing.sectionAt(pos);
        if (section != curSection) changeSection(section, false);
        Conductor.songPosition = pos;
        recalculateSteps();
        positionViewport(pos);
    }

    function ensureSections(time:Float):Void {
        if (time < timing.start(timing.count)) return;
        // Batch additions: constructing the timeline once avoids quadratic work.
        var end = timing.start(timing.count);
        var endStep:Float = timing.steps[timing.count];
        var extended = false;
        while (time >= end && _song.notes.length < 10000) {
            endStep += addSection();
            end = timing.timeAt(endStep);
            extended = true;
        }
        if (extended) {
            rebuildTiming();
            markChartChanged();
        }
    }


	function generateUI():Void
	{
		while (bullshitUI.members.length > 0)
		{
			bullshitUI.remove(bullshitUI.members[0], true);
		}

		// general shit
		var title:FlxText = ChartEditorTheme.text(UI_box.x + 20, UI_box.y + 20, 300, "", 13);
		bullshitUI.add(title);
		/* 
			var loopCheck = new FlxUICheckBox(UI_box.x + 10, UI_box.y + 50, null, null, "Loops", 100, ['loop check']);
			loopCheck.checked = curNoteSelected.doesLoop;
			tooltips.add(loopCheck, {title: 'Section looping', body: "Whether or not it's a simon says style section", style: tooltipType});
			bullshitUI.add(loopCheck);

		 */
	}

    function addToolsUI():Void {
        var tab = new FlxUI(null, UI_box);
        tab.name = "Tools";
        var half = Std.int((panelW - 44) / 2);
        var third = Std.int((panelW - 48) / 3);
        tab.add(ChartEditorTheme.heading(16, 14, panelW - 32, "Chart tools"));
        tab.add(ChartEditorTheme.caption(16, 51, half, "RHYTHM SNAP"));
        var labels:Array<String> = [];
        for (value in snapValues) labels.push("1/" + value + (value == 12 || value == 24 || value == 48 ? " (triplet)" : ""));
        snapDrop = ChartEditorTheme.dropdown(16, 71, half, labels, function(id:String) {
            var index = Std.parseInt(id);
            if (index != null && index >= 0 && index < snapValues.length) {
                gridSnap = snapValues[index];
                updateGrid();
                showStatus("Snap: 1/" + gridSnap);
            }
        });
        snapDrop.selectedLabel = "1/16";

        tab.add(ChartEditorTheme.caption(28 + half, 51, half, "SECTION INDEX"));
        jumpStepper = ChartEditorTheme.stepper(28 + half, 73, 1, curSection, 0, 9999);
        tab.add(jumpStepper);
        tab.add(ChartEditorTheme.button(panelW - 70, 70, 54, 30, "Go", function() jumpToSection(Std.int(jumpStepper.value))));
        tab.add(ChartEditorTheme.caption(16, 125, panelW - 32, "EDIT SELECTION / CURRENT SECTION"));
        tab.add(ChartEditorTheme.button(16, 146, third, 34, "Select All", selectAll));
        tab.add(ChartEditorTheme.button(24 + third, 146, third, 34, "Quantize", quantize, "primary"));
        tab.add(ChartEditorTheme.button(32 + 2 * third, 146, third, 34, "Mirror L/R", mirrorNotes));
        tab.add(ChartEditorTheme.button(16, 190, third, 34, "Swap Sides", swapNotes));
        tab.add(ChartEditorTheme.button(24 + third, 190, third, 34, "Deduplicate", deduplicate));
        tab.add(ChartEditorTheme.button(32 + 2 * third, 190, third, 34, "Duplicate", duplicateSelection));
        tab.add(ChartEditorTheme.caption(16, 245, panelW - 32, "TIME OFFSET (MS)"));
        shiftStepper = ChartEditorTheme.stepper(16, 266, 5, 0, -60000, 60000);
        tab.add(shiftStepper);
        tab.add(ChartEditorTheme.button(28 + half, 263, half, 34, "Shift Time", function() shiftTime(shiftStepper.value)));

        tab.add(ChartEditorTheme.caption(16, 318, panelW - 32, "PREVIEW AND RECORDING"));
        var loop = ChartEditorTheme.check(16, 341, "Loop current section", 260);
        loop.checked = loopSection;
        loop.callback = function() {
            loopSection = loop.checked;
            loopIndex = curSection;
        };
        tab.add(loop);

        var record = ChartEditorTheme.check(16, 373, "Record notes with keys 1-8", 350);
        record.checked = recordMode;
        record.callback = function() {
            recordMode = record.checked;
            showStatus(recordMode ? "Record mode ON" : "Record mode OFF");
        };
        tab.add(record);

        var mute = ChartEditorTheme.check(16, 405, "Mute vocals", 200);
        mute.checked = muteVocals;
        mute.callback = function() {
            muteVocals = mute.checked;
            vocals.volume = muteVocals ? 0 : 1;
        };
        tab.add(mute);
        var autosave = ChartEditorTheme.check(16, 437, "Autosave edits", 200);
        autosave.checked = autosaveEnabled;
        autosave.callback = function() {
            autosaveEnabled = autosave.checked;
            if (autosaveEnabled) scheduleAutosave();
            else autosaveDelay = -1;
        };
        tab.add(autosave);
        toolsInfo = ChartEditorTheme.caption(16, 481, panelW - 32, "");
        tab.add(toolsInfo);
        tab.add(snapDrop);
        UI_box.addGroup(tab);
        UI_box.scrollFactor.set();
    }

    function fixedSprite(sprite:FlxSprite):FlxSprite {
        sprite.scrollFactor.set();
        add(sprite);
        return sprite;
    }

    function fixedText(x:Float, y:Float, w:Float, text:String, size:Int = 13, color:Int = ChartEditorTheme.TEXT, align:String = "left"):FlxText {
        var label = ChartEditorTheme.text(x, y, w, text, size, color, align);
        label.scrollFactor.set();
        add(label);
        return label;
    }

    function fixedButton(x:Float, y:Float, w:Int, h:Int, text:String, callback:Void->Void, kind:String = "normal"):FlxButton {
        var button = ChartEditorTheme.button(x, y, w, h, text, callback, kind);
        add(button);
        return button;
    }

    /** Fixed workspace: toolbar, transport, lane names and live metrics. */
    function addTransportUI():Void {
        var chartLeft = chartScreenX - GRID_SIZE;
        var chartWidth = GRID_SIZE * 9;
        var bodyHeight = chartBottom - 84;

        // Header, independently scrolling song position and global actions.
        fixedSprite(ChartEditorTheme.box(0, 0, FlxG.width, 68, ChartEditorTheme.PANEL, 0));
        fixedSprite(ChartEditorTheme.box(0, 67, FlxG.width, 1, ChartEditorTheme.BORDER, 0));
        fixedText(18, 8, leftW, "CHART EDITOR", 24);
        songLabel = fixedText(18, 39, leftW, _song.song, 14, ChartEditorTheme.ACCENT);
        songLabel.wordWrap = false;
        fixedText(chartLeft, 12, 118, "TIMELINE", 12, ChartEditorTheme.MUTED);
        transportTime = fixedText(chartLeft + 124, 9, chartWidth - 124, "", 15, ChartEditorTheme.TEXT, "right");
        timelineBG = fixedSprite(ChartEditorTheme.box(chartLeft, 39, chartWidth, 14, ChartEditorTheme.BG, ChartEditorTheme.BORDER));
        // Fine marks at quarters make the overall progress easy to read.
        for (i in 1...4)
            timelineBG.pixels.fillRect(new openfl.geom.Rectangle(Std.int(chartWidth * i / 4), 2, 1, 10), ChartEditorTheme.BORDER);
        timelineBG.dirty = true;
        timelineFill = fixedSprite(ChartEditorTheme.box(chartLeft + 1, 40, chartWidth - 2, 12, ChartEditorTheme.ACCENT, 0));
        timelineFill.origin.set(0, 0);
        timelineFill.scale.x = 0;
        timelineCursor = fixedSprite(ChartEditorTheme.box(chartLeft + 1, 36, 3, 20, ChartEditorTheme.TEXT, 0));

        var buttonCount = openedFromEditorMenu ? 4 : 3;
        var globalW = Std.int((panelW - (buttonCount - 1) * 8) / buttonCount);
        fixedButton(panelX, 19, globalW, 33, "Undo", undo);
        fixedButton(panelX + globalW + 8, 19, globalW, 33, "Redo", redo);
        fixedButton(panelX + (globalW + 8) * 2, 19, globalW, 33, "Save Chart", function() saveLevel(), "primary");
        if (openedFromEditorMenu)
            fixedButton(panelX + (globalW + 8) * 3, 19, globalW, 33, "ESC Back", requestExit);

        // Left transport and status card.
        fixedSprite(ChartEditorTheme.box(18, 84, leftW, bodyHeight, ChartEditorTheme.PANEL));
        var px = 32;
        var inner = leftW - 28;
        var half = Std.int((inner - 8) / 2);
        fixedText(px, 100, inner, "TRANSPORT", 13, ChartEditorTheme.MUTED);
        playbackBtn = fixedButton(px, 126, inner, 38, "Play", function() togglePlayback(), "primary");
        fixedButton(px, 174, half, 32, "< Section", function() changeSection(curSection - 1));
        fixedButton(px + half + 8, 174, half, 32, "Section >", function() jumpToSection(curSection + 1));
        fixedButton(px, 216, inner, 34, "Test Chart", playtest);
        fixedSprite(ChartEditorTheme.box(px, 270, inner, 1, ChartEditorTheme.BORDER, 0));

        tempoModeLabel = fixedText(px, 286, inner, "CURRENT TEMPO", 12, ChartEditorTheme.MUTED);
        bpmTxt = fixedText(px, 304, inner, "", 30, ChartEditorTheme.ACCENT);
        sectionLabel = fixedText(px, 345, inner, "", 14, ChartEditorTheme.TEXT);
        fixedSprite(ChartEditorTheme.box(px, 382, inner, 1, ChartEditorTheme.BORDER, 0));

        fixedText(px, 399, inner, "CHART STATS", 12, ChartEditorTheme.MUTED);
        chartMetrics = fixedText(px, 424, inner, "", 15);
        fixedSprite(ChartEditorTheme.box(px, 499, inner, 1, ChartEditorTheme.BORDER, 0));

        fixedText(px, 512, inner, "GRID ZOOM", 12, ChartEditorTheme.MUTED);
        fixedButton(px, 535, 36, 32, "-", function() setZoom(zoomIndex - 1));
        zoomButton = fixedButton(px + 42, 535, inner - 84, 32, "100%", function() setZoom(3));
        fixedButton(px + inner - 36, 535, 36, 32, "+", function() setZoom(zoomIndex + 1));
        fixedText(px, 573, inner, "CTRL+WHEEL  Zoom\nSPACE  Play / Pause\nA/D    Section\nENTER  PlayState", 12, ChartEditorTheme.MUTED);

        // Lane headers stay fixed above the vertical chart.
        fixedSprite(ChartEditorTheme.box(chartLeft, 84, GRID_SIZE, 54, 0xFF2A251F, ChartEditorTheme.BORDER));
        fixedText(chartLeft, 91, GRID_SIZE, "EVT", 12, ChartEditorTheme.EVENT, "center");
        // The palette follows the character role, not the physical side of the grid.
        leftLanePanel = fixedSprite(new FlxSprite(chartScreenX, 84).makeGraphic(GRID_SIZE * 4, 54, 0xFFFFFFFF));
        rightLanePanel = fixedSprite(new FlxSprite(chartScreenX + GRID_SIZE * 4, 84).makeGraphic(GRID_SIZE * 4, 54, 0xFFFFFFFF));
        leftLaneBar = fixedSprite(new FlxSprite(chartScreenX, 84).makeGraphic(GRID_SIZE * 4, 3, 0xFFFFFFFF));
        rightLaneBar = fixedSprite(new FlxSprite(chartScreenX + GRID_SIZE * 4, 84).makeGraphic(GRID_SIZE * 4, 3, 0xFFFFFFFF));
        leftLaneTitle = fixedText(chartScreenX + 40, 88, GRID_SIZE * 4 - 44, "", 15, ChartEditorTheme.ACCENT);
        rightLaneTitle = fixedText(chartScreenX + GRID_SIZE * 4 + 40, 88, GRID_SIZE * 4 - 44, "", 15, ChartEditorTheme.PURPLE);
        leftLaneCharacter = fixedText(chartScreenX + 40, 105, GRID_SIZE * 4 - 44, "", 11);
        rightLaneCharacter = fixedText(chartScreenX + GRID_SIZE * 4 + 40, 105, GRID_SIZE * 4 - 44, "", 11);
        for (label in [leftLaneTitle, rightLaneTitle, leftLaneCharacter, rightLaneCharacter]) label.wordWrap = false;
        for (lane in 0...8) {
            fixedText(chartScreenX + lane * GRID_SIZE, 120, GRID_SIZE, Std.string(lane + 1), 13,
                ChartEditorTheme.laneColor(lane), "center");
        }

        // Footer displays action feedback and playhead details without covering the grid.
        fixedSprite(ChartEditorTheme.box(0, chartBottom, FlxG.width, FlxG.height - chartBottom, ChartEditorTheme.PANEL, 0));
        fixedSprite(ChartEditorTheme.box(0, chartBottom, FlxG.width, 1, ChartEditorTheme.BORDER, 0));
        statusTxt = fixedText(18, chartBottom + 11, chartLeft - 30, "", 12, ChartEditorTheme.ACCENT);
        statusTxt.wordWrap = false;
        chartPosition = fixedText(chartLeft, chartBottom + 11, FlxG.width - chartLeft - 18, "", 12, ChartEditorTheme.MUTED, "right");
    }

    function formatTime(ms:Float):String {
        var total = Std.int(Math.max(0, ms) / 10); // centiseconds
        return StringTools.lpad(Std.string(Std.int(total / 6000)), "0", 2) + ":"
            + StringTools.lpad(Std.string(Std.int(total / 100) % 60), "0", 2) + "."
            + StringTools.lpad(Std.string(total % 100), "0", 2);
    }

    function updateInterface():Void {
        if (songLabel == null) return;
        var playing = FlxG.sound.music.playing;
        var current = FlxG.sound.music.time;
        var length = FlxG.sound.music.length;
        var progress = length > 0 ? FlxMath.bound(current / length, 0, 1) : 0;
        songLabel.text = (chartDirty ? "* " : "") + _song.song
            + (activeChartFile != null ? " / " + activeChartFile.difficulty.toUpperCase() : "");
        songLabel.color = chartDirty ? ChartEditorTheme.EVENT : ChartEditorTheme.ACCENT;
        transportTime.text = formatTime(current) + " / " + formatTime(length);
        playbackBtn.label.text = playing ? "Pause" : "Play";
        timelineFill.scale.x = progress;
        timelineCursor.x = timelineBG.x + 1 + (timelineBG.width - 3) * progress;
        bpmTxt.text = FlxMath.roundDecimal(Conductor.bpm, 1) + " BPM";
        if (tempoModeLabel != null) tempoModeLabel.text = timing.tempo != null ? "TEMPO / AUTO" : "CURRENT TEMPO";
        var mustHit = _song.notes[curSection].mustHitSection;
        sectionLabel.text = "Section " + curSection + " / " + (_song.notes.length - 1) + "\n" + TimeSignature.label(TimeSignature.of(_song.notes[curSection])) + " | " + (mustHit ? "PLAYER" : "OPPONENT");
        sectionLabel.color = roleColor(mustHit);
        chartMetrics.text = "Notes   " + totalNotes + "\nEvents  " + _song.events.length
            + "\nSelect  " + selectionNotes.length + "N / " + selectionEvents.length + "E";
        leftLaneTitle.text = mustHit ? "PLAYER" : "OPPONENT";
        rightLaneTitle.text = mustHit ? "OPPONENT" : "PLAYER";
        leftLaneTitle.color = roleColor(mustHit);
        rightLaneTitle.color = roleColor(!mustHit);
        leftLanePanel.color = rolePanel(mustHit);
        rightLanePanel.color = rolePanel(!mustHit);
        leftLaneBar.color = roleColor(mustHit);
        rightLaneBar.color = roleColor(!mustHit);
        leftLaneCharacter.text = shortCharacter(mustHit ? _song.player1 : _song.player2);
        rightLaneCharacter.text = shortCharacter(mustHit ? _song.player2 : _song.player1);
        statusTxt.text = statusTime > 0 ? statusMessage : (_file != null ? "EXPORT PENDING - ESC TO UNLOCK" : (recordMode ? "RECORD MODE" : "READY"));
        statusTxt.color = recordMode ? ChartEditorTheme.DANGER : ChartEditorTheme.ACCENT;
        chartPosition.text = "STEP " + curStep + "   BEAT " + curBeat + "   SNAP 1/" + gridSnap
            + (loopSection ? "   LOOP" : "") + (recordMode ? "   REC" : "")
            + (autosaveEnabled ? (autosaveDelay >= 0 ? "   AUTOSAVE..." : "   AUTOSAVE ON") : "   AUTOSAVE OFF");
        if (toolsInfo != null) toolsInfo.text = "Undo " + undoStack.length + " / Redo " + redoStack.length;
        // A visible underline and brighter tab tint identify the active panel.
        if (activeTabLine != null) {
            var names = ["Song", "Section", "Note", "Events", "Tools"];
            for (name in names) {
                var tab = UI_box.getTab(name);
                if (Std.isOfType(tab, flixel.addons.ui.FlxUIButton)) {
                    var b:flixel.addons.ui.FlxUIButton = cast tab;
                    var selected = name == UI_box.selected_tab_id;
                    b.color = selected ? 0xFF3B676D : ChartEditorTheme.SURFACE;
                    if (selected) {
                        activeTabLine.x = b.x;
                        activeTabLine.y = b.y + b.height - 2;
                        activeTabLine.scale.x = b.width;
                    }
                }
            }
        }
    }

    function syncSongUI():Void {
        syncingUI = true;
        if (typingShit != null) typingShit.text = _song.song;
        if (stageInput != null) stageInput.text = _song.stage == null ? "" : _song.stage;
        if (gfInput != null) gfInput.text = _song.gfVersion == null ? "" : _song.gfVersion;
        if (noteSkinInput != null) noteSkinInput.text = _song.noteSkin == null ? "" : _song.noteSkin;
        noteSkinRefreshPending = false;
        if (songBpmStepper != null) songBpmStepper.value = _song.bpm;
        if (songSpeedStepper != null) songSpeedStepper.value = _song.speed;
        if (voicesCheck != null) voicesCheck.checked = _song.needsVoices;
        if (playerDrop != null) playerDrop.selectedLabel = _song.player1;
        if (opponentDrop != null) opponentDrop.selectedLabel = _song.player2;
        syncingUI = false;
    }

    override function getEvent(id:String, sender:Dynamic, data:Dynamic, ?params:Array<Dynamic>) {
        if (leaving || subState != null || syncingUI || _song == null || timing == null || _song.notes[curSection] == null) return;
        var sec = _song.notes[curSection];
        if (id == FlxUICheckBox.CLICK_EVENT && (sender is FlxUICheckBox)) {
            var check:FlxUICheckBox = cast sender;
            switch (check.name) {
                case "check_mustHit":
                    if (sec.mustHitSection != check.checked) {
                        recordUndoState();
                        sec.mustHitSection = check.checked;
                        invalidateSectionTiles(curSection);
                        updateHeads();
                        showStatus("Section " + curSection + ": " + (sec.mustHitSection ? "PLAYER left / OPPONENT right" : "OPPONENT left / PLAYER right"));
                    }
                case "check_changeBPM":
                    if (timing.tempo != null) { updateSectionUI(); showStatus("Edit BPM in Tempo automation"); return; }
                    if (sec.changeBPM != check.checked) {
                        recordUndoState();
                        sec.changeBPM = check.checked;
                        refreshTimingEdit();
                    }
                case "check_altAnim":
                    if (sec.altAnim != check.checked) {
                        recordUndoState();
                        sec.altAnim = check.checked;
                    }
                default:
            }
        } else if (id == FlxUINumericStepper.CHANGE_EVENT && (sender is FlxUINumericStepper)) {
            var nums:FlxUINumericStepper = cast sender;
            switch (nums.name) {
                case "section_length":
                    var value = Std.int(Math.max(1, nums.value));
                    if (sec.lengthInSteps != value) {
                        recordUndoState();
                        sec.lengthInSteps = value;
                        refreshTimingEdit();
                    }
                case "section_bpm":
                    if (timing.tempo != null) { updateSectionUI(); showStatus("Edit BPM in Tempo automation"); return; }
                    if (nums.value > 0 && sec.bpm != nums.value) {
                        recordUndoState();
                        sec.bpm = nums.value;
                        refreshTimingEdit();
                    }
                case "song_speed":
                    if (_song.speed != nums.value) {
                        recordUndoState();
                        _song.speed = nums.value;
                    }
                case "song_bpm":
                    if (timing.tempo != null) { syncSongUI(); showStatus("Edit BPM in Tempo automation"); return; }
                    if (nums.value > 0 && _song.bpm != nums.value) {
                        recordUndoState();
                        _song.bpm = nums.value;
                        tempBpm = _song.bpm;
                        refreshTimingEdit();
                    }
                default:
            }
        } else if (id == FlxUIInputText.ENTER_EVENT && sender == noteSkinInput) {
            enterUsedByHold = true;
            noteSkinInput.hasFocus = false;
            noteSkinRefreshPending = true; // Enter may explicitly retry a corrected JSON.
            refreshNoteSkinPreview();
        } else if (id == FlxUIInputText.ENTER_EVENT && sender == sustainInput) {
            enterUsedByHold = true;
            applyNoteProperties(true);
        } else if (id == FlxUIInputText.CHANGE_EVENT && (sender is FlxUIInputText)) {
            if (sender == sustainInput) {
                var value = readHoldInput();
                if (Math.isFinite(value)) setHoldValue(value, true);
            } else if (sender == typingShit && _song.song != typingShit.text) {
                recordUndoState();
                _song.song = typingShit.text;
            } else if (sender == stageInput) {
                var stage:String = stageInput.text == "" ? null : stageInput.text;
                if (_song.stage != stage) {
                    recordUndoState();
                    _song.stage = stage;
                }
            } else if (sender == gfInput) {
                var gf:String = gfInput.text == "" ? null : gfInput.text;
                if (_song.gfVersion != gf) {
                    recordUndoState();
                    _song.gfVersion = gf;
                }
            } else if (sender == noteSkinInput) {
                var value = game.NoteSkin.normalize(noteSkinInput.text);
                var skinId:String = value == "" ? null : value;
                if (_song.noteSkin != skinId) {
                    recordUndoState();
                    _song.noteSkin = skinId;
                    // Store immediately for save/test, but never load a partial ID
                    // and rebuild sprite templates on every keystroke.
                    noteSkinRefreshPending = true;
                }
            } else if ((sender == eventVar1 || sender == eventVar2) && !syncingEventFields
                && curSelectedEvents.length > 0) {
                var selected = curSelectedEvents[curEditingEventIndex];
                // Editing existing skin event values no longer requires
                // a second click on Update Event.
                if (selected != null && game.NoteSkin.isChangeEvent(selected.event)
                    && eventDropDown != null && game.NoteSkin.isChangeEvent(eventDropDown.selectedLabel)
                    && (selected.variable1 != eventVar1.text || selected.variable2 != eventVar2.text)) {
                    recordUndoState();
                    selected.variable1 = eventVar1.text;
                    selected.variable2 = eventVar2.text;
                }
            }
        }
    }

    function refreshNoteSkinPreview():Void {
        if (!noteSkinRefreshPending || _song == null) return;
        noteSkinRefreshPending = false;
        game.NoteSkin.beginSession();
        if (noteSkinInput != null) {
            syncingUI = true;
            noteSkinInput.text = _song.noteSkin == null ? "" : _song.noteSkin;
            syncingUI = false;
        }
        updateGrid();
        var id = game.NoteSkin.normalize(_song.noteSkin);
        if (game.NoteSkin.isLoadable(id) && game.NoteSkin.load(id) == null)
            showStatus("Noteskin not found or invalid: " + id + " (using fallback)");
        else
            showStatus("Noteskin: " + (id == "" ? "default" : id));
    }

    function refreshTimingEdit():Void {
        rebuildTiming();
        // Keep absolute note times; move notes to the section that now contains them.
        var notes:Array<Array<Dynamic>> = [];
        var owners:Array<Bool> = [];
        for (section in _song.notes) {
            for (note in section.sectionNotes) {
                notes.push(cast note);
                owners.push(section.mustHitSection);
            }
        }
        var latest:Float = 0;
        for (note in notes) latest = Math.max(latest, note[0]);
        for (event in _song.events) latest = Math.max(latest, event.strumtime);
        ensureSections(Math.min(latest, audioLimit()));
        for (section in _song.notes) section.sectionNotes = [];
        for (i in 0...notes.length) {
            var note = notes[i];
            var dest = timing.sectionAt(note[0]);
            // Preserve which character plays the note, even if section ownership changes.
            if (owners[i] != _song.notes[dest].mustHitSection && note[1] >= 0 && note[1] < 8)
                note[1] = (Std.int(note[1]) + 4) % 8;
            _song.notes[dest].sectionNotes.push(note);
        }
        seek(FlxG.sound.music.time);
        updateGrid();
        updateSectionUI();
    }

    function sectionStartTime(?section:Int):Float {
        return timing.start(section == null ? curSection : section);
    }

    function clearKeyboardFocus():Void {
        var fields:Array<FlxInputText> = [typingShit, stageInput, gfInput, noteSkinInput, inputNoteType, sustainInput, eventVar1, eventVar2];
        for (field in fields) if (field != null) field.hasFocus = false;
        for (stepper in [stepperLength, stepperSectionBPM, songBpmStepper, songSpeedStepper, copyStepper, jumpStepper, shiftStepper]) {
            if (stepper == null) continue;
            var field:Dynamic = Reflect.field(stepper, "text_field");
            if (field == null) field = Reflect.field(stepper, "textField");
            if (field != null) Reflect.setProperty(field, "hasFocus", false);
        }
    }

    function keyboardFocus():Bool {
        var fields:Array<FlxInputText> = [typingShit, stageInput, gfInput, noteSkinInput, inputNoteType, sustainInput, eventVar1, eventVar2];
        for (field in fields) if (field != null && field.visible && field.hasFocus) return true;
        var steppers = [stepperLength, stepperSectionBPM, songBpmStepper, songSpeedStepper, copyStepper, jumpStepper, shiftStepper];
        for (stepper in steppers) {
            if (stepper == null) continue;
            // Compatible with flixel-ui versions using the embedded text_field.
            var field:Dynamic = Reflect.field(stepper, "text_field");
            if (field == null) field = Reflect.field(stepper, "textField");
            if (field != null && Reflect.field(field, "visible") != false && Reflect.field(field, "hasFocus") == true) return true;
        }
        return false;
    }

    function mouseOnPanel():Bool {
        var screen = FlxG.mouse.getScreenPosition();
        var over = screen.x < chartScreenX - GRID_SIZE || screen.x >= chartScreenX + 8 * GRID_SIZE
            || screen.y < chartTop || screen.y >= chartBottom;
        screen.put();
        return over;
    }

    function updatePlayhead():Void {
        var time:Float = FlxG.sound.music.time;
        if (FlxG.sound.music.playing && loopSection && loopIndex < timing.count && time >= timing.end(loopIndex)) {
            var loopStart = timing.start(loopIndex);
            seek(loopStart, false);
            time = FlxG.sound.music.time;
            resetHitsoundClock(loopStart, true, true);
            updateHitsounds(time);
        }
        ensureSections(time);
        var section = timing.sectionAt(time);
        if (section != curSection && !isSelecting) changeSection(section, false);
        Conductor.songPosition = time;
        recalculateSteps();
        positionViewport(time);
        if (FlxG.sound.music.playing && _song.needsVoices && vocals.length > 0 && time < vocals.length && Math.abs(vocals.time - time) > 85) {
            vocals.time = time;
            if (!vocals.playing && time < vocals.length) vocals.play();
        }
    }

    override function update(elapsed:Float) {
        if (leaving || system.StateTransition.isBusy()) return;
        // Process native save notifications on the editor's update, not inside
        // the dialog's callback. Never gate this update on _file != null.
        if (finishPendingExport()) return;
        if (_file != null && exportRecoveryDelay >= 0) {
            exportRecoveryDelay -= elapsed;
            if (exportRecoveryDelay <= 0) {
                recoverUnconfirmedExport();
                return;
            }
        }
        if (modalClosing) { modalClosing = false; return; }
        // Sound scheduling must run before waveform analysis/viewport work.
        if (FlxG.sound.music != null) updateHitsounds(FlxG.sound.music.time);
        updateWaveformProgress();
        updatePlayhead();
        var panel = mouseOnPanel();
        var focus = keyboardFocus();
        if (FlxG.keys.justPressed.ESCAPE) {
            if (_file != null) {
                // Escape here belongs to the editor, not the native dialog.
                // Allow recovery even if the OS never sent a focus event.
                recoverUnconfirmedExport();
                return;
            }
            if (focus) clearKeyboardFocus();
            else if (isSelecting || selectionNotes.length > 0 || selectionEvents.length > 0
                || curSelectedNote != null || curSelectedEvents.length > 0) {
                isSelecting = false;
                selectionBox.visible = false;
                clearSelection();
                updateGrid();
            } else if (openedFromEditorMenu) requestExit();
            return;
        }
        var ctrl = FlxG.keys.pressed.CONTROL;
        var shift = FlxG.keys.pressed.SHIFT;
        var mouse = FlxG.mouse.getScreenPosition();
        var mouseX:Float = mouse.x - chartScreenX;
        var mouseY:Float = mouse.y + FlxG.camera.scroll.y;
        mouse.put();
        var gridMouse = !panel && mouseX >= -GRID_SIZE && mouseX < GRID_SIZE * 8
            && mouseY >= 0 && mouseY < worldY(Math.min(audioLimit() + 1, timing.start(timing.count)));

        dummyArrow.visible = gridMouse && !isSelecting;
        if (gridMouse) {
            dummyArrow.scale.set(1, noteSize() / GRID_SIZE);
            dummyArrow.updateHitbox();
            hoverLane = Math.floor(mouseX / GRID_SIZE);
            dummyArrow.x = hoverLane * GRID_SIZE;
            var raw = timing.timeAt(mouseY / pixelsPerStep());
            hoverTime = FlxG.keys.pressed.ALT ? raw : timing.snap(raw, gridSnap, false);
            dummyArrow.y = worldY(hoverTime);
            dummyArrow.alpha = 0.20;
        }

        if (gridMouse && shift && FlxG.mouse.justPressed) {
            togglePlayback(false);
            isSelecting = true;
            clearSelection();
            startMousePos.set(mouseX, mouseY);
            selectionBox.visible = true;
        }

        if (isSelecting) {
            mouseX = FlxMath.bound(mouseX, -GRID_SIZE, GRID_SIZE * 8);
            mouseY = FlxMath.bound(mouseY, Math.max(0, chartTop + FlxG.camera.scroll.y),
                Math.max(0, Math.min(worldY(timing.start(timing.count)), chartBottom + FlxG.camera.scroll.y)));
            var x = Math.min(mouseX, startMousePos.x);
            var y = Math.min(mouseY, startMousePos.y);
            var w = Math.max(1, Math.abs(mouseX - startMousePos.x));
            var h = Math.max(1, Math.abs(mouseY - startMousePos.y));
            selectionBox.scale.set(w, h);
            selectionBox.updateHitbox();
            selectionBox.setPosition(x, y);
            if (FlxG.mouse.justReleased) {
                isSelecting = false;
                selectionBox.visible = false;
                for (note in curRenderedNotes.members) {
                    if (note != null && note.x < x + w && note.x + note.width > x && note.y < y + h && note.y + note.height > y)
                        selectionNotes.push(noteSources.get(note));
                }
                for (ev in curRenderedEvents.members) {
                    if (ev != null && ev.x < x + w && ev.x + ev.width > x && ev.y < y + h && ev.y + ev.height > y)
                        selectionEvents.push(ev.thisEvent);
                }
                if (selectionNotes.length > 0) curSelectedNote = selectionNotes[0];
                updateGrid();
                updateNoteUI();
            }
        } else if (gridMouse && !shift && (FlxG.mouse.justPressed || FlxG.mouse.justPressedRight)) {
            var right = FlxG.mouse.justPressedRight;
            if (mouseX >= 0) {
                var hit:FlxSprite = null;
                for (note in curRenderedNotes.members) {
                    if (note != null && containsPoint(note, mouseX, mouseY)) {
                        if (hit == null || Math.abs(note.y - mouseY) < Math.abs(hit.y - mouseY)) hit = note;
                    }
                }
                if (hit != null) {
                    if (ctrl || right) selectNote(hit);
                    else deleteNote(hit);
                } else if (!right) addNote();
            } else {
                var eventHit:Event = null;
                for (event in curRenderedEvents.members) {
                    if (event != null && containsPoint(event, mouseX, mouseY)) {
                        if (eventHit == null || Math.abs(event.y - mouseY) < Math.abs(eventHit.y - mouseY)) eventHit = event;
                    }
                }
                if (eventHit != null) {
                    if (right || ctrl) {
                        var t = eventHit.thisEvent.strumtime;
                        if (!ctrl) clearSelection();
                        if (!selectionEvents.contains(eventHit.thisEvent)) selectionEvents.push(eventHit.thisEvent);
                        curSelectedEvents = _song.events.filter(function(e) return Math.abs(e.strumtime - t) < 0.5);
                        curEditingEventIndex = 0;
                        UI_box.selected_tab_id = "Events";
                        loadCurEvent();
                        updateGrid();
                    } else deleteEvent(eventHit);
                } else if (!right) {
                    UI_box.selected_tab_id = "Events";
                    addEvent();
                }
            }
        }

        // Timeline input is screen-space, not affected by the moving camera.
        if (timelineBG != null && FlxG.mouse.justPressed) {
            var point = FlxG.mouse.getScreenPosition();
            if (point.x >= timelineBG.x && point.x < timelineBG.x + timelineBG.width
                && point.y >= timelineBG.y && point.y < timelineBG.y + timelineBG.height)
                seek((point.x - timelineBG.x) / timelineBG.width * FlxG.sound.music.length);
            point.put();
        }

        if (!FlxG.keys.pressed.ENTER) enterUsedByHold = false;
        if (!focus && !isSelecting) {
            if (ctrl) {
                if (!panel && FlxG.mouse.wheel != 0) setZoom(zoomIndex + (FlxG.mouse.wheel > 0 ? 1 : -1));
                if (FlxG.keys.justPressed.Z) { if (shift) redo(); else undo(); }
                else if (FlxG.keys.justPressed.Y) redo();
                else if (FlxG.keys.justPressed.S) { saveLevel(); return; }
                else if (FlxG.keys.justPressed.A) selectAll();
                else if (FlxG.keys.justPressed.C) copySelection();
                else if (FlxG.keys.justPressed.X) { copySelection(); deleteSelection(); }
                else if (FlxG.keys.justPressed.V) pasteSelection(snappedPlayhead());
            } else {
                if (FlxG.keys.justPressed.SPACE) togglePlayback();
                if (FlxG.keys.justPressed.ENTER && !enterUsedByHold) { launchPlayState(); return; }
                if (FlxG.keys.justPressed.BACKSPACE || FlxG.keys.justPressed.DELETE) deleteSelection();
                if (FlxG.keys.justPressed.Q) changeNoteSustain(-1);
                if (FlxG.keys.justPressed.E) changeNoteSustain(1);
                if (FlxG.keys.justPressed.R) resetSection(shift);
                if (FlxG.keys.justPressed.TAB) UI_box.selected_tab = (UI_box.selected_tab + (shift ? 4 : 1)) % 5;
                var hasSelection = selectionNotes.length > 0 || selectionEvents.length > 0;
                if (hasSelection) {
                    if (FlxG.keys.justPressed.UP) moveSelection(-1, 0);
                    if (FlxG.keys.justPressed.DOWN) moveSelection(1, 0);
                    if (FlxG.keys.justPressed.LEFT) moveSelection(0, -1);
                    if (FlxG.keys.justPressed.RIGHT) moveSelection(0, 1);
                } else {
                    if (FlxG.keys.justPressed.LEFT) changeSection(curSection - (shift ? 4 : 1));
                    if (FlxG.keys.justPressed.RIGHT) jumpToSection(curSection + (shift ? 4 : 1));
                }
                if (FlxG.keys.justPressed.A) changeSection(curSection - (shift ? 4 : 1));
                if (FlxG.keys.justPressed.D) jumpToSection(curSection + (shift ? 4 : 1));

                if (!panel && (FlxG.keys.pressed.W || FlxG.keys.pressed.S)) {
                    var direction = FlxG.keys.pressed.W ? -1 : 1;
                    if (!shift) seek(FlxG.sound.music.time + direction * 700 * elapsed);
                    else if (FlxG.keys.justPressed.W || FlxG.keys.justPressed.S)
                        seek(timing.timeAt(timing.stepAt(FlxG.sound.music.time) + direction * 16.0 / gridSnap));
                }
                if (!panel && FlxG.mouse.wheel != 0)
                    seek(timing.timeAt(timing.stepAt(FlxG.sound.music.time) - FlxG.mouse.wheel * 0.4));
                if (recordMode) recordKeyboard();
            }
        }

        if (autosaveDelay >= 0) {
            autosaveDelay -= elapsed;
            if (autosaveDelay <= 0) {
                autosaveDelay = -1;
                if (autosaveEnabled) autosaveSong();
            }
        }
        if (dirtyCheckDelay >= 0) {
            dirtyCheckDelay -= elapsed;
            if (dirtyCheckDelay <= 0) refreshDirty();
        }
        if (statusTime > 0) statusTime -= elapsed;
        updateInterface();
        super.update(elapsed);
        if (leaving || subState != null) return;
        if (noteSkinRefreshPending && (noteSkinInput == null || !noteSkinInput.hasFocus || !noteSkinInput.visible))
            refreshNoteSkinPreview();
        // MusicBeatState uses global stepCrochet; restore accurate editor step after its update.
        recalculateSteps();
    }

    function recalculateSteps():Int {
        Conductor.syncTempo(FlxG.sound.music.time);
        curStep = Math.floor(timing.stepAt(FlxG.sound.music.time) + 0.000001);
        updateBeat();
        return curStep;
    }

    function resetSection(songBeginning:Bool = false):Void {
        changeSection(songBeginning ? 0 : curSection);
    }

    function changeSection(sec:Int = 0, ?updateMusic:Bool = true):Void {
        if (sec < 0 || sec >= _song.notes.length) return;
        if (updateMusic && timing.start(sec) > audioLimit()) {
            showStatus("Section is beyond the audio");
            return;
        }
        curSection = sec;
        if (updateMusic) {
            togglePlayback(false);
            if (loopSection) loopIndex = curSection;
            FlxG.sound.music.time = FlxMath.bound(timing.start(sec), 0, audioLimit());
            if (vocals.length > 0) vocals.time = FlxG.sound.music.time;
        }
        if (timing.tempo != null) Conductor.syncTempo(FlxG.sound.music == null ? 0 : FlxG.sound.music.time);
        else Conductor.changeBPM(15000.0 / timing.stepMs(curSection));
        updateSectionUI();
        recalculateSteps();
        if (updateMusic) positionViewport(FlxG.sound.music.time);
    }

    function jumpToSection(sec:Int):Void {
        if (sec < 0) return;
        if (sec >= _song.notes.length) {
            // Extend only inside the actual track.
            if (timing.start(timing.count) > audioLimit()) {
                showStatus("End of audio");
                return;
            }
            recordUndoState();
            var end = timing.start(timing.count);
            var endStep:Float = timing.steps[timing.count];
            while (_song.notes.length <= sec && end <= audioLimit() && _song.notes.length < 10000) {
                endStep += addSection();
                end = timing.timeAt(endStep);
            }
            rebuildTiming();
        }
        changeSection(Std.int(Math.min(sec, _song.notes.length - 1)));
    }

    function copySection(?sectionNum:Int = 1):Void {
        var from = curSection - sectionNum;
        if (from < 0 || from == curSection || from >= _song.notes.length) {
            showStatus("Section does not exist");
            return;
        }
        recordUndoState();
        clearSelection();
        var source:Array<Dynamic> = _song.notes[from].sectionNotes.copy();
        for (n in source) {
            var note:Array<Dynamic> = cast n;
            var copy = note.copy();
            var relativeSteps = timing.stepAt(note[0]) - timing.steps[from];
            var holdSteps = timing.stepAt(note[0] + note[2]) - timing.stepAt(note[0]);
            var targetStep = timing.steps[curSection] + relativeSteps;
            copy[0] = timing.timeAt(targetStep);
            copy[2] = Math.max(0, timing.timeAt(targetStep + holdSteps) - copy[0]);
            if (copy[0] >= timing.start(curSection) && copy[0] < timing.end(curSection) && copy[0] <= audioLimit() && !noteExists(copy[0], copy[1])) {
                _song.notes[curSection].sectionNotes.push(copy);
                selectionNotes.push(copy);
            }
        }
        updateGrid();
        showStatus("Section copied");
    }

    function updateSectionUI():Void {
        if (stepperLength == null) return;
        var sec = _song.notes[curSection];
        syncingUI = true;
        stepperLength.value = sec.lengthInSteps;
        check_mustHitSection.checked = sec.mustHitSection;
        check_altAnim.checked = sec.altAnim;
        check_changeBPM.checked = sec.changeBPM;
        stepperSectionBPM.value = sec.bpm;
        var meter = TimeSignature.of(sec);
        meterNumerator = meter.numerator;
        meterDenominator = meter.denominator;
        updateMeterDraft();
        if (jumpStepper != null) jumpStepper.value = curSection;
        syncingUI = false;
        updateHeads();
    }

    function updateHeads():Void {
        if (leftIcon == null || rightIcon == null) return;
        try {
            var mustHit = _song.notes[curSection].mustHitSection;
            var key = _song.player1 + ":" + _song.player2 + ":" + mustHit;
            if (headKey == key) return;
            var p1 = loadHealthIconFromCharacter(_song.player1);
            var p2 = loadHealthIconFromCharacter(_song.player2);
            headKey = key;
            leftIcon.changeIcon(mustHit ? p1 : p2);
            rightIcon.changeIcon(mustHit ? p2 : p1);
            leftIcon.setGraphicSize(32, 32);
            leftIcon.updateHitbox();
            rightIcon.setGraphicSize(32, 32);
            rightIcon.updateHitbox();
            leftIcon.setPosition(chartScreenX + 5, 86);
            rightIcon.setPosition(chartScreenX + GRID_SIZE * 4 + 5, 86);
        } catch (e:Dynamic) {
            Logger.log("Chart editor: cannot load character icon: " + e);
        }
    }

	function loadHealthIconFromCharacter(char:String) {
        if (iconCache.exists(char)) return iconCache.get(char);
        var path=system.AssetCatalog.dataPath("characters/"+char+".json",true);
        if (path==null) {
            iconCache.set(char,char);
            return char;
        }
        var rawJson=system.AssetCatalog.readText(path);
        var json:game.Character.CharJson=cast Json.parse(rawJson);
        iconCache.set(char, json.healthIcon);
        return json.healthIcon;
    }


    function holdLength(note:Array<Dynamic>):Float {
        var value = Std.parseFloat(Std.string(note[2]));
        return Math.isFinite(value) ? Math.max(0, value) : 0;
    }

    function holdText(value:Float):String {
        return Std.string(FlxMath.roundDecimal(value, 3));
    }

    function syncHoldInput():Void {
        if (sustainInput == null) return;
        var old = syncingUI;
        syncingUI = true;
        sustainInput.text = holdText(curSelectedNote != null ? holdLength(curSelectedNote) : brushSustain);
        syncingUI = old;
        updateHoldInfo();
    }

    function updateHoldInfo():Void {
        if (sustainInfo == null) return;
        sustainInfo.color = ChartEditorTheme.ACCENT;
        if (selectionNotes.length == 0) {
            sustainInfo.text = "NEW NOTE: " + holdText(brushSustain) + " ms - set length before placing";
        } else {
            var length = holdLength(selectionNotes[0]);
            var mixed = false;
            for (note in selectionNotes) if (Math.abs(holdLength(note) - length) > 0.001) mixed = true;
            var start:Float = selectionNotes[0][0];
            var steps = timing.stepAt(start + length) - timing.stepAt(start);
            sustainInfo.text = selectionNotes.length + " SELECTED / " + (mixed ? "Mixed lengths" : holdText(length) + " ms (" + FlxMath.roundDecimal(steps, 2) + " steps)")
                + "\nChanges apply instantly";
        }
    }

    function updateNoteUI():Void {
        holdEditSession = false;
        syncHoldInput();
        if (curSelectedNote == null || inputNoteType == null) return;
        syncingUI = true;
        inputNoteType.text = curSelectedNote.length > 3 && curSelectedNote[3] != null ? curSelectedNote[3] : "";
        syncingUI = false;
    }

    inline function pixelsPerStep():Float return GRID_SIZE * zoomValues[zoomIndex] / 100.0;
    inline function worldY(time:Float):Float return timing.stepAt(time) * pixelsPerStep();
    inline function noteSize():Int return Std.int(FlxMath.bound(pixelsPerStep() * 16 / gridSnap, 8, GRID_SIZE));
    inline function containsPoint(sprite:FlxSprite, x:Float, y:Float):Bool {
        return x >= sprite.x && x < sprite.x + sprite.width && y >= sprite.y && y < sprite.y + sprite.height;
    }

    function setZoom(index:Int):Void {
        index = Std.int(FlxMath.bound(index, 0, zoomValues.length - 1));
        if (index == zoomIndex) return;
        zoomIndex = index;
        if (zoomButton != null) zoomButton.label.text = zoomValues[index] + "%";
        clearGridChunks();
        clearGridTextures();
        gridStyle = zoomIndex + ":" + gridSnap;
        clearNoteSprites();
        viewportBucket = -99999;
        positionViewport(FlxG.sound.music.time);
    }

    function positionViewport(time:Float):Void {
        if (timing == null) return;
        var y = worldY(time);
        FlxG.camera.scroll.set(-chartScreenX, y - (chartTop + chartBottom) / 2);
        if (strumLine != null) {
            strumLine.y = y;
            playheadGlow.y = y - 3;
        }
        refreshViewport(time);
        updatePassedNotes(y);
    }

    function applyPassedNoteStyle(sprite:FlxSprite, level:Int):Void {
        // Selected notes take priority over the played state. Never replace
        // their existing blue selection shader or alter their opacity.
        if (sprite == null || sprite.shader == selectShader) return;
        var style:shaders.ChartPassedNoteShader = null;
        if (level > 0) {
            style = passedNoteShaders.get(level);
            if (style == null) {
                style = new shaders.ChartPassedNoteShader(level / ChartPassedNoteStyle.LEVELS);
                passedNoteShaders.set(level, style);
            }
        }
        // Re-use one immutable shader per step of the transition. No per-note
        // uniform writes (which would corrupt other sprites in a shared batch).
        if (sprite.shader != style) sprite.shader = style;
    }

    // No opacity animation: the noteskin keeps its original coverage.
    // Compute the treatment from the current playhead for natural rewinding
    // and scrubbing, even if the cached viewport does not need rebuilding.
    function updatePassedNotes(playheadY:Float):Void {
        var span = ChartPassedNoteStyle.fadeSpan(noteSize());
        for (note in noteSprites.keys()) {
            var head = noteSprites.get(note);
            if (head.shader == selectShader) continue;
            applyPassedNoteStyle(head, ChartPassedNoteStyle.head(playheadY, head.y, span));
            if (holdEndPositions.exists(note)) {
                var endY = holdEndPositions.get(note);
                // A sustain is one visual object: its ribbon and cap always
                // have exactly the same tone, with no bright seam at the join.
                var holdLevel = ChartPassedNoteStyle.sustain(playheadY, head.y, endY, span);
                applyPassedNoteStyle(tailSprites.get(note), holdLevel);
                applyPassedNoteStyle(holdCaps.get(note), holdLevel);
            }
        }
    }

    inline function roleColor(player:Bool):Int return player ? ChartEditorTheme.ACCENT : ChartEditorTheme.PURPLE;
    inline function rolePanel(player:Bool):Int return player ? 0xFF1E4245 : 0xFF3B2C51;

    function shortCharacter(value:String):String {
        if (value == null) return "";
        return value.length > 19 ? value.substr(0, 16) + "..." : value;
    }

    function removeSectionMarkers(key:String):Void {
        var labels = sectionMarkers.get(key);
        if (labels == null) return;
        for (label in labels) {
            sectionMarkerGroup.remove(label, true);
            label.destroy();
        }
        sectionMarkers.remove(key);
    }

    function removeGridTile(key:String):Void {
        var tile = gridChunks.get(key);
        if (tile != null) {
            sectionBGs.remove(tile, true);
            tile.destroy();
            gridChunks.remove(key);
        }
        removeSectionMarkers(key);
        if (waveChunks.exists(key)) {
            var wave = waveChunks.get(key);
            waveformGroup.remove(wave, true);
            wave.destroy();
            waveChunks.remove(key);
        }
    }

    function invalidateSectionTiles(sec:Int):Void {
        var prefix = sec + ":";
        for (key in [for (id in gridChunks.keys()) id])
            if (StringTools.startsWith(key, prefix)) removeGridTile(key);
        viewportBucket = -99999;
        positionViewport(FlxG.sound.music.time);
    }

    function addSectionMarkers(key:String, sec:Int, absolute:Int):Void {
        var mustHit = _song.notes[sec].mustHitSection;
        var y = absolute * pixelsPerStep() + 2;
        var fontSize = pixelsPerStep() <= 24 ? 9 : 12;
        var labels:Array<FlxText> = [];
        var number = ChartEditorTheme.text(-GRID_SIZE, y, GRID_SIZE, "S" + sec, fontSize, ChartEditorTheme.EVENT, "center");
        labels.push(number);
        for (side in 0...2) {
            var player = ChartTimeline.playerLane(side * 4, mustHit);
            var tag = ChartEditorTheme.text(side * GRID_SIZE * 4 + 4, y, GRID_SIZE * 4 - 8,
                (player ? "PLAYER" : "OPPONENT") + (side == 0 ? " / " + TimeSignature.label(TimeSignature.of(_song.notes[sec])) : ""),
                fontSize, roleColor(player), "center");
            // Draw labels below notes so an arrow at the section start remains clickable.
            labels.push(tag);
        }
        for (label in labels) {
            label.wordWrap = false;
            sectionMarkerGroup.add(label);
        }
        sectionMarkers.set(key, labels);
    }

    function clearGridChunks():Void {
        for (key in [for (id in sectionMarkers.keys()) id]) removeSectionMarkers(key);
        for (sprite in gridChunks) sprite.destroy();
        for (sprite in waveChunks) sprite.destroy();
        sectionBGs.clear();
        waveformGroup.clear();
        gridChunks.clear();
        waveChunks.clear();
        viewportBucket = -99999;
    }

    function clearGridTextures():Void {
        for (sprite in gridTextures) sprite.destroy();
        gridTextures.clear();
    }

    function clearNoteSprites():Void {
        for (sprite in noteSprites) sprite.destroy();
        for (sprite in tailSprites) sprite.destroy();
        for (sprite in holdCaps) sprite.destroy();
        for (sprite in eventSprites) sprite.destroy();
        curRenderedNotes.clear();
        curRenderedSustains.clear();
        holdCapGroup.clear();
        curRenderedEvents.clear();
        noteSprites.clear();
        tailSprites.clear();
        holdCaps.clear();
        holdEndPositions.clear();
        eventSprites.clear();
        noteSources.clear();
    }

    // Only actual chart edits re-index the song; transport never rebuilds the index.
    function updateGrid():Void {
        if (timing == null || curRenderedNotes == null) return;
        var stage = ChartNoteArt.resolveStage(_song);
        var skin = noteSkinRefreshPending ? noteArtSkin : game.NoteSkin.forSong(_song);
        if (noteArtStage != stage || noteArtSkin != skin) {
            clearNoteSprites();
            noteArt.destroy();
            noteArt = new ChartNoteArt(stage, 150, 1, skin);
            noteArtSkin = skin;
            noteArtStage = stage;
        }
        var existing:haxe.ds.ObjectMap<Array<Dynamic>, Bool> = new haxe.ds.ObjectMap();
        renderNotes = [];
        totalNotes = 0;
        for (sec in _song.notes) for (raw in sec.sectionNotes) {
            var n:Array<Dynamic> = cast raw;
            existing.set(n, true);
            totalNotes++;
            var lane = Std.int(n[1]);
            var time:Float = n[0];
            if (lane >= 0 && lane < 8 && Math.isFinite(time)) {
                var type:String = n.length > 3 && n[3] != null ? n[3] : "";
                noteArt.preload(lane, type, holdLength(n) > 0);
                renderNotes.push({data: n, time: time, endTime: time + holdLength(n)});
            }
        }
        renderNotes.sort(function(a,b) return Reflect.compare(a.time,b.time));
        refreshHitsoundTrack();
        prefixEnd = [];
        var maxEnd:Float = -1;
        for (n in renderNotes) {
            maxEnd = Math.max(maxEnd, n.endTime);
            prefixEnd.push(maxEnd);
        }
        renderEvents = _song.events.copy();
        renderEvents.sort(function(a,b) return Reflect.compare(a.strumtime,b.strumtime));
        selectionNotes = selectionNotes.filter(function(n) return existing.exists(n));
        selectionEvents = selectionEvents.filter(function(e) return _song.events.contains(e));
        if (curSelectedNote != null && !existing.exists(curSelectedNote)) curSelectedNote = null;
        if (curSelectedNote == null && selectionNotes.length > 0) curSelectedNote = selectionNotes[0];
        if (sustainInput != null && !sustainInput.hasFocus) syncHoldInput();
        else updateHoldInfo();
        curSelectedEvents = curSelectedEvents.filter(function(e) return _song.events.contains(e));
        curEditingEventIndex = curSelectedEvents.length == 0 ? 0 : Std.int(Math.min(curEditingEventIndex, curSelectedEvents.length - 1));
        clearNoteSprites();
        // Ordinary note edits retain the grid and waveform. Only grid settings invalidate them.
        var style = zoomIndex + ":" + gridSnap;
        if (style != gridStyle) {
            clearGridChunks();
            clearGridTextures();
            gridStyle = style;
        }
        viewportBucket = -99999;
        positionViewport(FlxG.sound.music.time);
    }

    function refreshViewport(time:Float):Void {
        var step = timing.stepAt(time);
        // Keep more than a screen of preloaded tiles; section boundaries are not special.
        var bucket = Math.floor(step / 8);
        if (bucket == viewportBucket) return;
        viewportBucket = bucket;
        var radius = Math.ceil(FlxG.height / pixelsPerStep()) + 16;
        var from = Math.max(0, bucket * 8 - radius);
        var to = Math.min(timing.steps[timing.count], bucket * 8 + radius + 8);
        var fromTime = timing.timeAt(from);
        var toTime = timing.timeAt(to);
        var keep:Map<String, Bool> = new Map();
        var first = timing.sectionAtStep(from);
        var last = timing.sectionAtStep(to);
        for (sec in first...(last + 1)) {
            var length = timing.steps[sec + 1] - timing.steps[sec];
            var local = Std.int(Math.max(0, Math.floor((from - timing.steps[sec]) / 8) * 8));
            while (local < length && timing.steps[sec] + local <= to) {
                var chunkLength = Std.int(Math.min(8, length - local));
                var key = sec + ":" + local;
                keep.set(key, true);
                if (!gridChunks.exists(key)) {
                    var absolute = timing.steps[sec] + local;
                    var mustHit = _song.notes[sec].mustHitSection;
                    var meter = TimeSignature.of(_song.notes[sec]);
                    var textureKey = chunkLength + ":" + (local == 0) + ":" + mustHit + ":" + TimeSignature.label(meter)
                        + ":" + (local % TimeSignature.barSteps(meter));
                    var texture = gridTextures.get(textureKey);
                    if (texture == null) {
                        texture = new FlxSprite();
                        drawGridTile(texture, local, chunkLength, mustHit, meter);
                        gridTextures.set(textureKey, texture);
                    }
                    var tile = new FlxSprite(-GRID_SIZE, absolute * pixelsPerStep()).loadGraphic(texture.graphic);
                    gridChunks.set(key, tile);
                    sectionBGs.add(tile);
                    if (local == 0) addSectionMarkers(key, sec, absolute);
                }
                // Waveform tiles are independent of grid tiles. They can arrive
                // after the async/chunked PCM analysis without rebuilding notes.
                if (waveRenderKey != "" && !waveChunks.exists(key)) {
                    var absolute = timing.steps[sec] + local;
                    var wave = makeWaveTile(absolute, chunkLength);
                    waveChunks.set(key, wave);
                    waveformGroup.add(wave);
                }
                local += chunkLength;
            }
        }
        for (key in [for (id in gridChunks.keys()) id]) if (!keep.exists(key)) removeGridTile(key);

        // Binary search includes long holds whose heads are earlier than the viewport.
        var lo = 0;
        var hi = prefixEnd.length;
        while (lo < hi) {
            var mid = (lo + hi) >> 1;
            if (prefixEnd[mid] < fromTime) lo = mid + 1; else hi = mid;
        }
        var wanted:haxe.ds.ObjectMap<Array<Dynamic>, Bool> = new haxe.ds.ObjectMap();
        var i = lo;
        while (i < renderNotes.length && renderNotes[i].time <= toTime) {
            var item = renderNotes[i++];
            if (item.endTime < fromTime) continue;
            var n = item.data;
            wanted.set(n, true);
            if (!noteSprites.exists(n)) {
                var lane = Std.int(n[1]);
                var type:String = n.length > 3 && n[3] != null ? n[3] : "";
                var sprite = noteArt.arrow(lane, type, noteSize());
                sprite.setPosition(lane * GRID_SIZE + (GRID_SIZE - sprite.width) / 2, worldY(item.time));
                if (selectionNotes.contains(n)) sprite.shader = selectShader;
                noteSprites.set(n, sprite);
                noteSources.set(sprite, n);
                curRenderedNotes.add(sprite);
                if (item.endTime > item.time) {
                    var selected = selectionNotes.contains(n);
                    var center = lane * GRID_SIZE + GRID_SIZE / 2;
                    // Nudge the entire sustain a few pixels up under its head,
                    // scaled with zoom so the join stays clean at all grid sizes.
                    var startY = sprite.y + sprite.height * 0.42;
                    // Compute both endpoints in musical step space, even across BPM changes.
                    var endY = worldY(item.endTime);
                    var length = endY - sprite.y;
                    holdEndPositions.set(n, endY);
                    var sustain = noteArt.editorHold(lane, type, sprite, center, startY, length, selected);
                    // The entire selected hold receives the same blue ink accent
                    // as its head, including the seamless ribbon and rounded cap.
                    if (selected) {
                        sustain.body.shader = selectShader;
                        sustain.cap.shader = selectShader;
                    }
                    tailSprites.set(n, sustain.body);
                    curRenderedSustains.add(sustain.body);
                    holdCaps.set(n, sustain.cap);
                    holdCapGroup.add(sustain.cap);
                }
            }
        }
        for (n in [for (key in noteSprites.keys()) key]) if (!wanted.exists(n)) {
            var sprite = noteSprites.get(n);
            noteSources.remove(sprite);
            curRenderedNotes.remove(sprite, true);
            sprite.destroy();
            noteSprites.remove(n);
            holdEndPositions.remove(n);
            if (tailSprites.exists(n)) {
                var tail = tailSprites.get(n);
                curRenderedSustains.remove(tail, true);
                tail.destroy();
                tailSprites.remove(n);
            }
            if (holdCaps.exists(n)) {
                var cap = holdCaps.get(n);
                holdCapGroup.remove(cap, true);
                cap.destroy();
                holdCaps.remove(n);
            }
        }
        lo = 0;
        hi = renderEvents.length;
        while (lo < hi) {
            var mid = (lo + hi) >> 1;
            if (renderEvents[mid].strumtime < fromTime) lo = mid + 1; else hi = mid;
        }
        var wantedEvents:haxe.ds.ObjectMap<ChartEvent, Bool> = new haxe.ds.ObjectMap();
        i = lo;
        while (i < renderEvents.length && renderEvents[i].strumtime <= toTime) {
            var data = renderEvents[i++];
            wantedEvents.set(data, true);
            if (!eventSprites.exists(data)) {
                var ev = new Event(data);
                ev.setGraphicSize(noteSize(), noteSize());
                ev.updateHitbox();
                ev.setPosition(-GRID_SIZE + (GRID_SIZE - ev.width) / 2, worldY(data.strumtime));
                if (selectionEvents.contains(data)) ev.shader = selectShader;
                eventSprites.set(data, ev);
                curRenderedEvents.add(ev);
            }
        }
        for (data in [for (key in eventSprites.keys()) key]) if (!wantedEvents.exists(data)) {
            var ev = eventSprites.get(data);
            curRenderedEvents.remove(ev, true);
            ev.destroy();
            eventSprites.remove(data);
        }
    }

    function drawGridTile(tile:FlxSprite, local:Int, length:Int, mustHit:Bool, meter:system.TimeSignature.MeterData):Void {
        var h = Std.int(length * pixelsPerStep());
        var w = GRID_SIZE * 9;
        tile.makeGraphic(w, h, ChartEditorTheme.BG, true);
        var bitmap = tile.pixels;
        for (lane in 0...9) {
            for (row in 0...length) {
                var dark = (lane + row + local) % 2 == 0;
                var player = ChartTimeline.playerLane(lane - 1, mustHit);
                var color = lane == 0 ? (dark ? 0xFF2A251F : 0xFF342D25)
                    : player ? (dark ? 0xFF17373B : 0xFF1D4547)
                    : (dark ? 0xFF30233E : 0xFF392A49);
                bitmap.fillRect(new openfl.geom.Rectangle(lane * GRID_SIZE, row * pixelsPerStep(), GRID_SIZE, pixelsPerStep()), color);
            }
            bitmap.fillRect(new openfl.geom.Rectangle(lane * GRID_SIZE, 0, 1, h), ChartEditorTheme.BORDER);
        }
        var interval = 16.0 / gridSnap;
        var tick = Math.ceil(local / interval - 0.000001);
        while (tick * interval < local + length) {
            var y = Math.round((tick * interval - local) * pixelsPerStep());
            if (pixelsPerStep() * interval >= 3)
                bitmap.fillRect(new openfl.geom.Rectangle(0, y, w, 1), 0xFF334355);
            tick++;
        }
        var beatSteps = TimeSignature.beatSteps(meter);
        var barSteps = TimeSignature.barSteps(meter);
        for (row in 0...length) {
            var pos = local + row;
            if (pos % barSteps == 0)
                bitmap.fillRect(new openfl.geom.Rectangle(0, row * pixelsPerStep(), w, 3), 0xFF7895AB);
            else if (pos % beatSteps == 0)
                bitmap.fillRect(new openfl.geom.Rectangle(0, row * pixelsPerStep(), w, 2), 0xFF526982);
        }
        bitmap.fillRect(new openfl.geom.Rectangle(GRID_SIZE * 5, 0, 2, h), ChartEditorTheme.BG);
        // Persistent color rails + a two-color section edge make a swap obvious at every zoom.
        bitmap.fillRect(new openfl.geom.Rectangle(GRID_SIZE, 0, 2, h), roleColor(mustHit));
        bitmap.fillRect(new openfl.geom.Rectangle(GRID_SIZE * 5, 0, 2, h), roleColor(!mustHit));
        if (local == 0) {
            bitmap.fillRect(new openfl.geom.Rectangle(0, 0, GRID_SIZE, 3), ChartEditorTheme.EVENT);
            bitmap.fillRect(new openfl.geom.Rectangle(GRID_SIZE, 0, GRID_SIZE * 4, 3), roleColor(mustHit));
            bitmap.fillRect(new openfl.geom.Rectangle(GRID_SIZE * 5, 0, GRID_SIZE * 4, 3), roleColor(!mustHit));
        }
        tile.dirty = true;
    }

    function clearWaveTiles():Void {
        for (sprite in waveChunks) sprite.destroy();
        waveformGroup.clear();
        waveChunks.clear();
        viewportBucket = -99999;
    }

    function resetAudioWaveforms():Void {
        for (cache in audioWaveforms) cache.close();
        audioWaveforms.clear();
        waveRenderKey = "";
        clearWaveTiles();
    }

    function setWaveStatus(value:String, failed:Bool = false):Void {
        if (waveStatus == null) return;
        if (waveStatus.text != value) waveStatus.text = value;
        waveStatus.color = failed ? 0xFFFFAA94 : ChartEditorTheme.MUTED;
    }

    function updateWaveformProgress():Void {
        var nextKey = "";
        if (!showWaveform) setWaveStatus("");
        else if (waveSource == "Voices" && !_song.needsVoices) {
            setWaveStatus("No voice track - choose Instrumental", true);
        } else {
            var cache = audioWaveforms.get(waveSource);
            if (cache == null) {
                var sound = waveSource == "Voices" ? vocals : FlxG.sound.music;
                cache = new ChartAudioWaveform(audioSong, waveSource, sound);
                audioWaveforms.set(waveSource, cache);
            }
            cache.pump();
            if (cache.ready) {
                nextKey = waveSource;
                setWaveStatus(cache.envelope.maxPeak > 0
                    ? "Waveform ready / " + waveSource : "Waveform ready / silent track");
            } else if (cache.error != "") setWaveStatus(cache.error.length <= 45 ? cache.error : "Waveform unavailable - Reload Audio", true);
            else setWaveStatus("Analysing " + waveSource + " " + cache.progress() + "%");
        }
        if (nextKey != waveRenderKey) {
            waveRenderKey = nextKey;
            clearWaveTiles();
        }
    }

    function makeWaveTile(step:Int, length:Int):FlxSprite {
        // Draw at real screen pixel resolution, rather than stretching 12 rows
        // per beat. Each row represents a genuine time interval in the chart.
        var rows = Std.int(Math.max(1, Math.round(length * pixelsPerStep())));
        var w = GRID_SIZE * 8;
        var wave = new FlxSprite(0, step * pixelsPerStep()).makeGraphic(w, rows, 0x00000000, true);
        var cache = audioWaveforms.get(waveRenderKey);
        if (cache == null || !cache.ready) return wave;
        var envelope = cache.envelope;
        var first = timing.timeAt(step);
        var last = timing.timeAt(step + length);
        var dt = (last - first) / rows;
        var cx = w / 2;
        var half = w * 0.43;
        // Two layers: true peak silhouette and RMS energy give vocals detail
        // without turning loud passages into a solid full-width rectangle.
        var peakColor:Int = waveSource == "Inst" ? 0x995F9FE6 : 0x9953BDCF;
        var rmsColor:Int = waveSource == "Inst" ? 0xDDA8C9FF : 0xDDA2E9DE;
        var rect = new openfl.geom.Rectangle();
        var bitmap = wave.pixels;
        bitmap.lock();
        for (row in 0...rows) {
            var start = first + row * dt;
            if (start >= envelope.durationMs) break;
            var amplitude = envelope.range(start, start + dt);
            var peak = Math.min(half, amplitude.peak * half);
            var rms = Math.min(peak, amplitude.rms * half * 1.4);
            var peakW = Std.int(Math.max(1, Math.round(peak * 2)));
            rect.setTo(Math.round(cx - peakW / 2), row, peakW, 1);
            bitmap.fillRect(rect, peakColor);
            if (rms > 0) {
                var rmsW = Std.int(Math.max(1, Math.round(rms * 2)));
                rect.setTo(Math.round(cx - rmsW / 2), row, rmsW, 1);
                bitmap.fillRect(rect, rmsColor);
            }
        }
        bitmap.unlock();
        wave.alpha = 0.82;
        wave.dirty = true;
        return wave;
    }

    private function addSection(lengthInSteps:Int = 0):Int {
        var previous = _song.notes.length == 0 ? null : TimeSignature.read(_song.notes[_song.notes.length - 1]);
        var length = lengthInSteps > 0 ? lengthInSteps : previous == null ? 16 : TimeSignature.barSteps(previous);
        var sec:SwagSection = {
            lengthInSteps: length,
            bpm: _song.bpm,
            changeBPM: false,
            mustHitSection: true,
            sectionNotes: [],
            typeOfSection: 0,
            altAnim: false
        };
        if (previous != null) sec.timeSignature = previous;
        _song.notes.push(sec);
        return length;
    }

    function clearSelection():Void {
        selectionNotes = [];
        selectionEvents = [];
        curSelectedNote = null;
        curSelectedEvents = [];
        curEditingEventIndex = 0;
        holdEditSession = false;
    }

    function selectNote(note:FlxSprite):Void {
        var data = noteSources.get(note);
        if (data == null) return;
        if (!FlxG.keys.pressed.CONTROL) clearSelection();
        if (!selectionNotes.contains(data)) selectionNotes.push(data);
        else if (FlxG.keys.pressed.CONTROL) selectionNotes.remove(data);
        curSelectedNote = selectionNotes.length == 0 ? null : selectionNotes[selectionNotes.length - 1];
        UI_box.selected_tab_id = "Note";
        updateGrid();
        updateNoteUI();
    }

    function selectAll():Void {
        clearSelection();
        for (note in _song.notes[curSection].sectionNotes) selectionNotes.push(cast note);
        for (ev in _song.events) if (ev.strumtime >= timing.start(curSection) && ev.strumtime < timing.end(curSection)) selectionEvents.push(ev);
        if (selectionNotes.length > 0) curSelectedNote = selectionNotes[0];
        updateGrid();
        updateNoteUI();
        showStatus("Current section selected");
    }

    function targetNotes():Array<Array<Dynamic>> {
        if (selectionNotes.length > 0 || selectionEvents.length > 0) return selectionNotes.copy();
        var result:Array<Array<Dynamic>> = [];
        for (note in _song.notes[curSection].sectionNotes) result.push(cast note);
        return result;
    }

    function targetEvents():Array<ChartEvent> {
        if (selectionNotes.length > 0 || selectionEvents.length > 0) return selectionEvents.copy();
        return _song.events.filter(function(e) return e.strumtime >= timing.start(curSection) && e.strumtime < timing.end(curSection));
    }

    function removeNoteData(note:Array<Dynamic>):Void {
        for (sec in _song.notes) if (sec.sectionNotes.remove(note)) return;
    }

    function deleteNote(note:FlxSprite):Void {
        var data = noteSources.get(note);
        if (data == null) return;
        recordUndoState();
        removeNoteData(data);
        updateGrid();
    }

    function deleteSelection():Void {
        if (selectionNotes.length == 0 && selectionEvents.length == 0) return;
        recordUndoState();
        for (note in selectionNotes) removeNoteData(note);
        for (ev in selectionEvents) _song.events.remove(ev);
        clearSelection();
        updateGrid();
        showStatus("Selection deleted");
    }

    function clearSection():Void {
        if (_song.notes[curSection].sectionNotes.length == 0) return;
        recordUndoState();
        _song.notes[curSection].sectionNotes = [];
        updateGrid();
    }

    function clearSong():Void {
        recordUndoState();
        for (sec in _song.notes) sec.sectionNotes = [];
        clearSelection();
        updateGrid();
        showStatus("All notes cleared - Ctrl+Z to undo");
    }

    function noteExists(time:Float, lane:Int):Bool {
        var sec = timing.sectionAt(time);
        for (n in _song.notes[sec].sectionNotes)
            if (Std.int(n[1]) == lane && Math.abs(n[0] - time) < 0.5) return true;
        return false;
    }

    function snappedPlayhead():Float {
        return FlxMath.bound(timing.snap(FlxG.sound.music.time, gridSnap), 0, audioLimit());
    }

    function insertNote(time:Float, lane:Int, sustain:Float, type:String):Array<Dynamic> {
        if (time < 0 || time > audioLimit() || lane < 0 || lane >= 8) return null;
        ensureSections(time);
        if (noteExists(time, lane)) return null;
        var data:Array<Dynamic> = [time, lane, Math.max(0, sustain), type];
        _song.notes[timing.sectionAt(time)].sectionNotes.push(data);
        return data;
    }

    private function addNote():Void {
        var time = hoverTime;
        var lane = hoverLane;
        if (time > audioLimit() || noteExists(time, lane)) return;
        recordUndoState();
        clearSelection();
        var data = insertNote(time, lane, brushSustain, inputNoteType.text);
        if (data != null) {
            curSelectedNote = data;
            selectionNotes.push(data);
        }
        if (FlxG.keys.pressed.CONTROL) {
            var mirror = insertNote(time, (lane + 4) % 8, brushSustain, inputNoteType.text);
            if (mirror != null) selectionNotes.push(mirror);
        }
        updateGrid();
        updateNoteUI();
    }

    function recordKeyboard():Void {
        var keys = FlxG.keys.justPressed;
        var pressed = [keys.ONE, keys.TWO, keys.THREE, keys.FOUR, keys.FIVE, keys.SIX, keys.SEVEN, keys.EIGHT];
        var time = FlxG.keys.pressed.ALT ? FlxG.sound.music.time : snappedPlayhead();
        var recorded = false;
        for (lane in 0...pressed.length) {
            if (!pressed[lane]) continue;
            ensureSections(time);
            if (noteExists(time, lane)) continue;
            if (!recorded) {
                recordUndoState();
                clearSelection();
                recorded = true;
            }
            var data = insertNote(time, lane, brushSustain, inputNoteType.text);
            if (data != null) {
                selectionNotes.push(data);
                curSelectedNote = data;
            }
        }
        if (recorded) {
            updateGrid();
            updateNoteUI();
        }
    }

    private function addEvent():Void {
        var time = hoverTime;
        if (time > audioLimit()) return;
        recordUndoState();
        clearSelection();
        var newEvent:ChartEvent = {
            strumtime: time,
            event: eventDropDown.selectedLabel,
            variable1: eventVar1.text,
            variable2: eventVar2.text
        };
        _song.events.push(newEvent);
        sortEvents();
        selectionEvents.push(newEvent);
        curSelectedEvents = [newEvent];
        curEditingEventIndex = 0;
        updateGrid();
        loadCurEvent();
    }

    function deleteEvent(event:Event):Void {
        recordUndoState();
        _song.events.remove(event.thisEvent);
        updateGrid();
    }

    function sortEvents():Void {
        _song.events.sort(function(a,b) return Reflect.compare(a.strumtime, b.strumtime));
    }

    function readHoldInput():Float {
        if (sustainInput == null) return Math.NaN;
        var value = StringTools.trim(sustainInput.text);
        value = StringTools.replace(value, ",", ".");
        var numeric = ~/^[0-9]+(\.[0-9]*)?$/;
        if (!numeric.match(value)) return Math.NaN;
        return Std.parseFloat(value);
    }

    function setHoldValue(value:Float, live:Bool = false):Void {
        if (!Math.isFinite(value)) return;
        value = Math.max(0, Math.min(60000, value));
        if (selectionNotes.length == 0) {
            brushSustain = value;
            updateHoldInfo();
            if (!live) syncHoldInput();
            return;
        }
        var changed = false;
        for (note in selectionNotes) if (Math.abs(holdLength(note) - value) > 0.00001) {
            changed = true;
            break;
        }
        if (changed) {
            if (!live || !holdEditSession) recordUndoState();
            else scheduleAutosave();
            holdEditSession = live;
            for (note in selectionNotes) note[2] = value;
            updateGrid();
        }
        if (!live) {
            holdEditSession = false;
            syncHoldInput();
            showStatus("Hold: " + holdText(value) + " ms (" + selectionNotes.length + " notes)");
        } else updateHoldInfo();
    }

    function stepHoldLength(start:Float, length:Float, direction:Float):Float {
        var startStep = timing.stepAt(start);
        var endStep = Math.max(startStep, timing.stepAt(start + length) + direction * 16.0 / gridSnap);
        return Math.max(0, Math.min(60000, timing.timeAt(endStep) - start));
    }

    function changeNoteSustain(direction:Float):Void {
        if (selectionNotes.length == 0) {
            setHoldValue(stepHoldLength(snappedPlayhead(), brushSustain, direction));
            return;
        }
        recordUndoState();
        for (note in selectionNotes) {
            note[2] = stepHoldLength(note[0], holdLength(note), direction);
        }
        holdEditSession = false;
        updateGrid();
        updateNoteUI();
        showStatus("Hold length updated");
    }

    function applyNoteProperties(sustain:Bool):Void {
        if (sustain) {
            var value = readHoldInput();
            if (!Math.isFinite(value)) {
                showStatus("Enter a valid sustain length in milliseconds");
                return;
            }
            setHoldValue(value);
            return;
        }
        if (selectionNotes.length == 0) {
            showStatus("Select notes first");
            return;
        }
        recordUndoState();
        for (note in selectionNotes) note[3] = inputNoteType.text;
        updateGrid();
        showStatus("Note properties applied");
    }

    function copySelection():Void {
        copyBuffer = [];
        copyBufferEvents = [];
        for (note in selectionNotes) copyBuffer.push(note.copy());
        for (ev in selectionEvents) copyBufferEvents.push([ev.strumtime, ev.event, ev.variable1, ev.variable2]);
        showStatus("Copied " + copyBuffer.length + " notes / " + copyBufferEvents.length + " events");
    }

    function pasteSelection(anchor:Float):Void {
        if (copyBuffer.length == 0 && copyBufferEvents.length == 0) return;
        var first:Float = Math.POSITIVE_INFINITY;
        for (note in copyBuffer) first = Math.min(first, note[0]);
        for (ev in copyBufferEvents) first = Math.min(first, ev[0]);
        // Keep relative timing in milliseconds, including any off-grid notes.
        recordUndoState();
        clearSelection();
        for (source in copyBuffer) {
            var copy = source.copy();
            var time:Float = anchor + source[0] - first;
            if (time < 0 || time > audioLimit()) continue;
            ensureSections(time);
            if (noteExists(time, Std.int(copy[1]))) continue;
            copy[0] = time;
            _song.notes[timing.sectionAt(time)].sectionNotes.push(copy);
            selectionNotes.push(copy);
        }
        for (ev in copyBufferEvents) {
            var time:Float = anchor + ev[0] - first;
            if (time < 0 || time > audioLimit()) continue;
            ensureSections(time);
            var copy:ChartEvent = {strumtime: time, event: ev[1], variable1: ev[2], variable2: ev[3]};
            _song.events.push(copy);
            selectionEvents.push(copy);
        }
        sortEvents();
        if (selectionNotes.length > 0) curSelectedNote = selectionNotes[0];
        updateGrid();
        updateNoteUI();
        showStatus("Pasted " + selectionNotes.length + " notes / " + selectionEvents.length + " events");
    }

    function duplicateSelection():Void {
        var notes = targetNotes();
        var events = targetEvents();
        if (notes.length == 0 && events.length == 0) return;
        clearSelection();
        selectionNotes = notes;
        selectionEvents = events;
        var latest:Float = 0;
        for (n in notes) latest = Math.max(latest, n[0]);
        for (ev in events) latest = Math.max(latest, ev.strumtime);
        copySelection();
        var anchor = timing.timeAt(timing.stepAt(latest) + 16.0 / gridSnap);
        pasteSelection(anchor);
    }

    function mirrorNotes():Void {
        var notes = targetNotes();
        if (notes.length == 0) return;
        recordUndoState();
        for (note in notes) {
            var lane = Std.int(note[1]);
            if (lane >= 0 && lane < 8) note[1] = Std.int(lane / 4) * 4 + 3 - lane % 4;
        }
        updateGrid();
        showStatus("Mirrored lanes");
    }

    function swapNotes():Void {
        var notes = targetNotes();
        if (notes.length == 0) return;
        recordUndoState();
        for (note in notes) {
            var lane = Std.int(note[1]);
            if (lane >= 0 && lane < 8) note[1] = (lane + 4) % 8;
        }
        updateGrid();
        showStatus("Swapped sides");
    }

    function deduplicate():Void {
        var notes = targetNotes();
        if (notes.length < 2) return;
        var unique:Map<String, Array<Dynamic>> = new Map();
        var removed = 0;
        for (note in notes) {
            // Only exact duplicates, not distinct note types or hold lengths.
            var key = Json.stringify(note);
            if (unique.exists(key)) {
                if (removed == 0) recordUndoState();
                removeNoteData(note);
                removed++;
            } else unique.set(key, note);
        }
        updateGrid();
        showStatus("Removed " + removed + " duplicate notes");
    }

    function moveNoteTime(note:Array<Dynamic>, newTime:Float):Void {
        var time = FlxMath.bound(newTime, 0, audioLimit());
        removeNoteData(note);
        ensureSections(time);
        note[0] = time;
        _song.notes[timing.sectionAt(time)].sectionNotes.push(note);
    }

    function quantize():Void {
        var notes = targetNotes();
        var events = targetEvents();
        if (notes.length == 0 && events.length == 0) return;
        recordUndoState();
        for (note in notes) moveNoteTime(note, timing.snap(note[0], gridSnap));
        for (ev in events) {
            ev.strumtime = FlxMath.bound(timing.snap(ev.strumtime, gridSnap), 0, audioLimit());
            ensureSections(ev.strumtime);
        }
        sortEvents();
        updateGrid();
        showStatus("Quantized to 1/" + gridSnap);
    }

    function shiftTime(ms:Float):Void {
        var notes = targetNotes();
        var events = targetEvents();
        if (ms == 0 || (notes.length == 0 && events.length == 0)) return;
        var earliest = Math.POSITIVE_INFINITY;
        var latest:Float = 0;
        for (note in notes) { earliest = Math.min(earliest, note[0]); latest = Math.max(latest, note[0]); }
        for (ev in events) { earliest = Math.min(earliest, ev.strumtime); latest = Math.max(latest, ev.strumtime); }
        if (latest > audioLimit() && ms > 0) { showStatus("Selection is beyond the audio"); return; }
        var delta = FlxMath.bound(ms, -earliest, audioLimit() - latest);
        recordUndoState();
        for (note in notes) moveNoteTime(note, note[0] + delta);
        for (ev in events) {
            ev.strumtime += delta;
            ensureSections(ev.strumtime);
        }
        sortEvents();
        updateGrid();
        showStatus("Shifted " + FlxMath.roundDecimal(delta, 2) + " ms");
    }

    function moveSelection(vertical:Int, horizontal:Int):Void {
        if (selectionNotes.length == 0 && (selectionEvents.length == 0 || vertical == 0)) return;
        var notes = selectionNotes.copy();
        var events = selectionEvents.copy();
        recordUndoState();
        for (note in notes) {
            if (vertical != 0) moveNoteTime(note, timing.timeAt(timing.stepAt(note[0]) + vertical * 16.0 / gridSnap));
            if (horizontal != 0) {
                var lane = Std.int(note[1]);
                if (lane >= 0 && lane < 8) note[1] = (lane + horizontal + 8) % 8;
            }
        }
        if (vertical != 0) {
            for (ev in events) {
                ev.strumtime = FlxMath.bound(timing.timeAt(timing.stepAt(ev.strumtime) + vertical * 16.0 / gridSnap), 0, audioLimit());
                ensureSections(ev.strumtime);
            }
            sortEvents();
            var time:Float = notes.length > 0 ? notes[0][0] : events[0].strumtime;
            if (timing.sectionAt(time) != curSection) seek(time);
        }
        updateGrid();
        updateNoteUI();
    }

    function launchPlayState():Void {
        if (leaving || subState != null || FlxG.sound.music == null) return;
        Logger.info("Launching full chart test: " + _song.song);
        testReturnSnapshot = snapshotSong();
        testReturnBaseline = savedChartSnapshot;
        testReturnFile = activeChartFile;
        testReturnFromMenu = openedFromEditorMenu;
        leaving = true;
        lastSection = curSection;
        if (autosaveEnabled && autosaveDelay >= 0) autosaveSong();
        autosaveDelay = -1;
        PlayState.SONG = cast Json.parse(testReturnSnapshot).song;
        var testLength = FlxG.sound.music.length;
        FlxG.sound.music.onComplete = null;
        FlxG.sound.music.stop();
        if (vocals != null) vocals.stop();
        system.StateTransition.switchTo(new PlayState(true, -1, testLength));
    }

    function openTempoAutomation():Void {
        if (leaving || subState != null || FlxG.sound.music == null) return;
        togglePlayback(false);
        clearKeyboardFocus();
        var initial = system.TempoMap.clean(_song.tempoAutomation, _song.bpm);
        var hasAutomation = initial.length > 0;
        // Seed the editor from the legacy section map. Hold segments reproduce
        // existing discrete BPM changes without accidentally ramping between them.
        if (!hasAutomation) {
            var last:Float = -1;
            for (i in 0...timing.count) {
                var bpm = 15000.0 / timing.stepMs(i);
                if (bpm != last) {
                    initial.push({time:timing.start(i), bpm:bpm, curve:"hold"});
                    last = bpm;
                }
            }
        }
        var previousUpdate = persistentUpdate;
        var previousDraw = persistentDraw;
        persistentUpdate = false;
        persistentDraw = true;
        openSubState(new TempoAutomationSubState(initial, hasAutomation, _song.bpm, audioLimit(), FlxG.sound.music.time,
            function(points:Array<system.TempoMap.TempoPoint>) {
                persistentUpdate = previousUpdate;
                persistentDraw = previousDraw;
                if (points == null) return; // Cancel is non-destructive.
                var oldPoints = system.TempoMap.clean(_song.tempoAutomation, _song.bpm);
                if (Json.stringify(oldPoints) == Json.stringify(points)) return;
                recordUndoState();
                if (points.length == 0) Reflect.deleteField(_song, "tempoAutomation");
                else _song.tempoAutomation = points;
                refreshTimingEdit();
                if (points.length > 0) ensureSections(audioLimit());
                updateGrid();
                showStatus(points.length == 0 ? "Section BPM restored" : "Tempo automation applied");
            }, _song.notes));
    }

    function playtest():Void {
        if (leaving || subState != null || FlxG.sound.music == null) return;
        togglePlayback(false);
        var start = FlxG.sound.music.time;
        Logger.info("Starting chart preview: " + _song.song + " at " + Std.int(start) + " ms");
        var fields:Array<FlxInputText> = [typingShit, stageInput, gfInput, noteSkinInput, inputNoteType, sustainInput, eventVar1, eventVar2];
        for (field in fields)
            if (field != null) field.hasFocus = false;
        var oldUpdate = persistentUpdate;
        var oldDraw = persistentDraw;
        persistentUpdate = false;
        // The preview is opaque: don't draw the whole editor a second time underneath it.
        persistentDraw = false;
        openSubState(new ChartPreviewSubState(_song, vocals, start, function(position:Float) {
            persistentUpdate = oldUpdate;
            persistentDraw = oldDraw;
            seek(position);
            lastSection = curSection;
            Logger.info("Chart preview finished at " + Std.int(position) + " ms");
            showStatus("Preview finished - playback paused");
        }));
    }

	private var daSpacing:Float = 0.3;

	function getNotes():Array<Dynamic>
	{
		var noteData:Array<Dynamic> = [];

		for (i in _song.notes)
		{
			noteData.push(i.sectionNotes);
		}

		return noteData;
	}

    /** Confirm only when the chart differs from the last successful export/load. */
    function confirmDiscard(message:String, action:Void->Void):Void {
        if (leaving || subState != null || system.StateTransition.isBusy()) return;
        clearKeyboardFocus();
        if (!refreshDirty()) { action(); return; }
        var wasPlaying = FlxG.sound.music.playing;
        togglePlayback(false);
        var oldUpdate = persistentUpdate;
        var oldDraw = persistentDraw;
        persistentUpdate = false;
        persistentDraw = true;
        openSubState(new ChartDiscardSubState(message, function(discard:Bool) {
            persistentUpdate = oldUpdate;
            persistentDraw = oldDraw;
            modalClosing = true;
            if (discard) action();
            // Cancel (or an unsuccessful replacement) returns to the same chart.
            if (!leaving && wasPlaying) togglePlayback(true);
        }));
    }

    function stopForDeparture():Void {
        leaving = true;
        // Discard must not overwrite the recovery slot with another autosave on exit.
        autosaveDelay = -1;
        if (FlxG.sound.music != null) {
            FlxG.sound.music.onComplete = null;
            FlxG.sound.music.stop();
        }
        if (vocals != null) vocals.stop();
    }

    function requestExit():Void {
        if (!openedFromEditorMenu) return;
        confirmDiscard("Leave without saving?", function() {
            lastSection = curSection;
            PlayState.SONG = savedChartSnapshot == null || savedChartSnapshot == ""
                ? null : cast Json.parse(savedChartSnapshot).song;
            stopForDeparture();
            FlxG.mouse.visible = false;
            FlxG.sound.playMusic(TitleState.freakyMenu);
            system.StateTransition.switchTo(new states.editors.EditorMenuState());
        });
    }

    function loadJson(song:String):Void {
        confirmDiscard("Reload chart and discard your changes?", function() {
            try {
                // Reload the actual selected JSON, not always the Normal chart.
                var sameSong = audioSong != null && song.toLowerCase() == audioSong.toLowerCase();
                var choice = sameSong ? activeChartFile : ChartEditorCatalog.find(song, song);
                var diff = sameSong && PlayState.storyDifficultyText != null && PlayState.storyDifficultyText != "" ? PlayState.storyDifficultyText : "normal";
                var loaded = choice != null ? ChartEditorDocument.loadFile(choice)
                    : ChartEditorDocument.load(song, Highscore.formatSong(song, diff));
                if (!ChartEditorDocument.hasAudio(loaded)) throw "Missing instrumental";
                Logger.info("Reloading chart: " + song);
                PlayState.SONG = loaded;
                PlayState.storyDifficultyText = choice != null ? choice.difficulty.toUpperCase() : diff.toUpperCase();
                if (choice != null) PlayState.storyWeek = choice.week;
                lastSection = 0;
                stopForDeparture();
                system.StateTransition.switchTo(new ChartingEditorState(false, null, choice, openedFromEditorMenu));
            } catch (e:Dynamic) {
                Logger.error("Could not reload chart " + song + ": " + e);
                showStatus("Could not reload chart or audio");
            }
        });
    }

    function loadAutosave():Void {
        var raw:String = FlxG.save.data.autosave;
        if (raw == null || raw == "") { showStatus("No autosave found"); return; }
        confirmDiscard("Restore autosave and discard current edits?", function() {
            try {
                var recovered = ChartEditorDocument.parse(raw);
                if (!ChartEditorDocument.hasAudio(recovered)) throw "Missing instrumental";
                var metadata:Dynamic = Json.parse(raw);
                var info:Dynamic = Reflect.field(metadata, "editorChart");
                var choice:ChartFile = null;
                if (info != null) {
                    var folder = Reflect.field(info, "folder");
                    var file = Reflect.field(info, "file");
                    if (Std.isOfType(folder, String) && Std.isOfType(file, String))
                        choice = ChartEditorCatalog.find(cast folder, cast file);
                }
                Logger.info("Restoring chart autosave: " + recovered.song);
                PlayState.SONG = recovered;
                PlayState.storyDifficultyText = choice != null ? choice.difficulty.toUpperCase() :
                    (info != null && Std.isOfType(Reflect.field(info, "difficulty"), String)
                        ? Std.string(Reflect.field(info, "difficulty")).toUpperCase() : "NORMAL");
                if (choice != null) PlayState.storyWeek = choice.week;
                lastSection = 0;
                stopForDeparture();
                // Recovering an autosave is not the same as exporting a chart.
                system.StateTransition.switchTo(new ChartingEditorState(false, savedChartSnapshot, choice, openedFromEditorMenu));
            } catch (e:Dynamic) {
                Logger.error("Chart autosave restore failed: " + e);
                showStatus("Invalid autosave or missing audio");
            }
        });
    }

	function autosaveSong():Void
	{
        FlxG.save.data.autosave = Json.stringify({
            "song": _song,
            "editorChart": {
                folder: activeChartFile != null && audioSong != null && _song.song.toLowerCase() == audioSong.toLowerCase() ? activeChartFile.folder : _song.song.toLowerCase(),
                file: chartExportStem(),
                difficulty: activeChartFile != null ? activeChartFile.difficulty : PlayState.storyDifficultyText
            }
        });
		FlxG.save.flush();
	}

    function chartExportStem():String {
        if (activeChartFile != null && audioSong != null && _song.song.toLowerCase() == audioSong.toLowerCase())
            return activeChartFile.file;
        var diff = PlayState.storyDifficultyText == null || PlayState.storyDifficultyText == "" ? "normal" : PlayState.storyDifficultyText;
        return Highscore.formatSong(_song.song, diff);
    }

    override public function onFocusLost():Void {
        if (_file != null) {
            exportLostFocus = true;
            exportRecoveryDelay = -1;
        }
        super.onFocusLost();
    }

    override public function onFocus():Void {
        super.onFocus();
        if (_file != null && exportLostFocus) {
            exportLostFocus = false;
            // Give OpenFL a few active frames after the dialog closes. Do NOT
            // start the timeout while a user is still selecting a filename.
            exportRecoveryDelay = EXPORT_REFOCUS_GRACE;
            FlxG.keys.reset();
            FlxG.mouse.reset();
        }
    }

    private function saveLevel():Void {
        if (leaving || subState != null || system.StateTransition.isBusy()) return;
        if (_file != null) {
            // An explicit retry is not allowed to start a second native dialog.
            // A lost callback can be cleared with Escape, or after refocus.
            if (!finishPendingExport()) showStatus("Export pending - Esc to unlock");
            return;
        }
        if (_song.song == null || _song.song.trim() == "") {
            showStatus("Enter a song name first");
            return;
        }
        try {
            clearKeyboardFocus();
            togglePlayback(false);
            var json = {"song": _song};
            var data:String = Json.stringify(json, null, "\t");
            if (data == null || data.length == 0) throw "Empty chart";
            // Remember exactly the version being exported. The user can keep
            // editing if a save notification is delayed.
            pendingSaveSnapshot = Json.stringify(json);
            pendingSaveResult = null;
            pendingSaveError = null;
            exportLostFocus = false;
            exportRecoveryDelay = -1;
            _file = new FileReference();
            _file.addEventListener(openfl.events.Event.COMPLETE, onSaveComplete);
            _file.addEventListener(openfl.events.Event.CANCEL, onSaveCancel);
            _file.addEventListener(IOErrorEvent.IO_ERROR, onSaveError);
            var filename = chartExportStem() + ".json";
            Logger.info("Exporting chart: " + filename);
            showStatus("Exporting chart...");
            _file.save(data.trim(), filename);
        } catch (e:Dynamic) {
            // Includes synchronous native dialog errors as well as serialization
            // errors. Never retain a pending export on this path.
            clearPendingExport();
            Logger.error("Chart export failed: " + Std.string(e));
            showStatus("Could not save chart");
        }
    }

    function queueExportResult(event:openfl.events.Event, result:String, ?error:String):Void {
        // Ignore duplicate or stale notifications from an abandoned dialog.
        if (_file == null || event == null ||
            (event.currentTarget != _file && event.target != _file) || pendingSaveResult != null) return;
        pendingSaveError = error;
        pendingSaveResult = result;
    }

    function onSaveComplete(event:openfl.events.Event):Void {
        queueExportResult(event, "complete");
    }

    function onSaveCancel(event:openfl.events.Event):Void {
        queueExportResult(event, "cancel");
    }

    function onSaveError(event:IOErrorEvent):Void {
        queueExportResult(event, "error", event.text);
    }

    function clearPendingExport():Void {
        var file = _file;
        // Invalidate this reference before unregistering the callbacks.
        _file = null;
        pendingSaveSnapshot = null;
        pendingSaveResult = null;
        pendingSaveError = null;
        exportLostFocus = false;
        exportRecoveryDelay = -1;
        if (file != null) {
            file.removeEventListener(openfl.events.Event.COMPLETE, onSaveComplete);
            file.removeEventListener(openfl.events.Event.CANCEL, onSaveCancel);
            file.removeEventListener(IOErrorEvent.IO_ERROR, onSaveError);
        }
    }

    function resetExportInput():Void {
        // A release/Enter/Escape may have happened in the OS window, rather
        // than in the game. Do not feed stale inputs into the chart editor.
        FlxG.keys.reset();
        FlxG.mouse.reset();
    }

    function finishPendingExport():Bool {
        if (_file == null || pendingSaveResult == null) return false;
        var result = pendingSaveResult;
        var exportedSnapshot = pendingSaveSnapshot;
        var error = pendingSaveError;
        // Release the dialog before touching the document or any UI.
        clearPendingExport();
        resetExportInput();
        switch (result) {
            case "complete":
                if (exportedSnapshot != null) savedChartSnapshot = exportedSnapshot;
                refreshDirty();
                Logger.success("Chart export completed: " + _song.song);
                showStatus(chartDirty ? "Chart saved - newer edits unsaved" : "Chart saved");
            case "cancel":
                Logger.debug("Chart export cancelled");
                showStatus("Save cancelled");
            default:
                Logger.error("Chart export failed: " + _song.song + (error == null ? "" : " - " + error));
                showStatus("Could not save chart");
        }
        return true;
    }

    function recoverUnconfirmedExport():Void {
        if (_file == null || finishPendingExport()) return;
        // The native dialog might already have written the file. Do not claim
        // success or change the saved baseline without a COMPLETE event.
        clearPendingExport();
        resetExportInput();
        Logger.warn("Chart export callback missing; editor unlocked. Check the exported file before retrying.");
        showStatus("Export unconfirmed - check file and retry");
    }

    override public function destroy():Void {
        stopHitsoundChannels();
        if (hitsoundTrack != null) {
            hitsoundTrack.destroy();
            hitsoundTrack = null;
        }
        hitsoundAsset = null;
        Conductor.clearTempoAutomation();
        clearPendingExport();
        if (subState != null && Std.isOfType(subState, ChartPreviewSubState)) {
            var preview:ChartPreviewSubState = cast subState;
            preview.stopAudio();
        }
        if (autosaveDelay >= 0 && autosaveEnabled) autosaveSong();
        resetAudioWaveforms();
        if (FlxG.sound.music != null) {
            FlxG.sound.music.onComplete = null;
        }
        if (vocals != null) {
            vocals.stop();
            FlxG.sound.list.remove(vocals, true);
            vocals.destroy();
            vocals = null;
        }
        // Flixel destroys visible members; cached template sprites are not group members.
        clearGridTextures();
        noteArt.destroy();
        super.destroy();
    }
}
