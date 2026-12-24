package states.editors.character;

import flixel.FlxG;
import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.FlxObject;
import flixel.math.FlxPoint;
import flixel.group.FlxGroup;
import flixel.text.FlxText;
import flixel.ui.FlxButton;
import flixel.addons.ui.FlxInputText;
import flixel.addons.ui.FlxUIInputText;
import flixel.addons.display.FlxBackdrop;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.util.FlxColor;
import game.Character.CharJson;
import game.Character.AnimStuff;
import game.Character.CharacterGraphic;
import game.CharacterAtlasGhost;
import states.editors.charting.ChartEditorTheme as Theme;
import openfl.display.BitmapData;
import openfl.geom.Rectangle;
import openfl.net.FileReference;
import openfl.events.Event;
import openfl.events.IOErrorEvent;
import openfl.utils.Assets;

using StringTools;

private typedef EditorRow = {
    var bg:FlxSprite;
    var stripe:FlxSprite;
    var name:FlxText;
    var meta:FlxText;
    var index:Int;
}

/** A character workspace with a clipped, independent preview camera. */
class CharacterEditorState extends MusicBeatState {
    var char:Character;
    var characterToAdd:String = "bf";
    var charList:Array<String> = [];
    var curAnim:Int = -1;
    var healthIcon:FlxSprite;
    var loadedIcon:String = null;
    var ghostAnim:CharacterAtlasGhost;
    var camGame:FlxCamera;
    var camHUD:FlxCamera;
    var camFollow:FlxObject;
    var camFolPoint:FlxSprite;
    var originPoint:FlxSprite;
    var grid:FlxBackdrop;
    var stageLayer:FlxGroup;
    var stageLoaded:Bool = false;
    var stageVisible:Bool = false;
    var previewPlayer:Bool = false;
    var previewPaused:Bool = false;
    var previewRepeat:Bool = false;
    var showMarkers:Bool = true;

    var leftW:Int;
    var rightW:Int;
    var rightX:Int;
    var viewX:Int;
    var viewY:Int;
    var viewW:Int;
    var viewH:Int;
    var bottomY:Int;
    var panelY:Int = 62;
    var rows:Array<EditorRow> = [];
    var filtered:Array<Int> = [];
    var firstRow:Int = 0;
    var browserMode:Bool = false;
    var inspectorMode:Bool = false;
    var searchText:FlxUIInputText;
    var searchLast:String = "";
    var listTitle:FlxText;
    var listCount:FlxText;
    var charListButton:FlxButton;
    var animListButton:FlxButton;
    var titleText:FlxText;
    var statusText:FlxText;
    var stageButton:FlxButton;
    var playerButton:FlxButton;
    var markerButton:FlxButton;
    var ghostButton:FlxButton;
    var playButton:FlxButton;
    var repeatButton:FlxButton;
    var zoomText:FlxText;
    var frameText:FlxText;
    var offsetText:FlxText;
    var progressBack:FlxSprite;
    var progressFill:FlxSprite;
    var charTabButton:FlxButton;
    var animTabButton:FlxButton;
    var charPanel:FlxGroup;
    var animPanel:FlxGroup;
    var allInputs:Array<FlxInputText> = [];

    var imageInputText:FlxUIInputText;
    var healthIconInputText:FlxUIInputText;
    var scaleInput:FlxUIInputText;
    var singInput:FlxUIInputText;
    var posXInput:FlxUIInputText;
    var posYInput:FlxUIInputText;
    var camXInput:FlxUIInputText;
    var camYInput:FlxUIInputText;
    var flipButton:FlxButton;
    var aaButton:FlxButton;
    var draftFlip:Bool = false;
    var draftAA:Bool = true;
    var animationInputText:FlxUIInputText;
    var animationNameInputText:FlxUIInputText;
    var animationIndicesInputText:FlxUIInputText;
    var fpsInput:FlxUIInputText;
    var offsetXInput:FlxUIInputText;
    var offsetYInput:FlxUIInputText;
    var loopButton:FlxButton;
    var draftLoop:Bool = false;
    var originalAnimName:String = null;

    var undoStack:Array<String> = [];
    var redoStack:Array<String> = [];
    var savedSnapshot:String = "";
    var appliedDirty:Bool = false;
    var lastDraft:Bool = false;
    var offsetHoldKey:Int = -1;
    var holdTime:Float = 0;
    var repeatTime:Float = 0;
    var dragging:Bool = false;
    var dragX:Float = 0;
    var dragY:Float = 0;
    var lastFrameLabel:String = "";
    var pendingAction:Void->Void;
    var confirmGroup:FlxGroup;
    var confirmMessage:FlxText;
    var leaving:Bool = false;
    var editorReady:Bool = false;
    var _file:FileReference;
    var savingSnapshot:String;

    override public function create():Void {
        if (FlxG.sound.music != null) FlxG.sound.music.stop();
        FlxG.mouse.visible = true;

        // Main logical resolution is 1280x720; the sidebars respond to wider windows.
        leftW = Std.int(Math.max(198, Math.min(256, FlxG.width * 0.19)));
        rightW = Std.int(Math.max(310, Math.min(362, FlxG.width * 0.28)));
        rightX = FlxG.width - rightW - 10;
        bottomY = FlxG.height - 44;
        viewX = leftW + 20;
        viewY = panelY + 43;
        viewW = rightX - viewX - 10;
        viewH = bottomY - 103 - viewY;

        camGame = new FlxCamera(viewX, viewY, viewW, viewH, 1);
        camGame.bgColor = 0xFF101A27;
        camHUD = new FlxCamera();
        camHUD.bgColor.alpha = 0;
        FlxG.cameras.reset(camGame);
        FlxG.cameras.add(camHUD);
        FlxCamera.defaultCameras = [camGame];

        var tile = new BitmapData(128, 128, false, 0xFF101A27);
        for (i in 0...4) {
            var c = i == 0 ? 0xFF2A3D51 : 0xFF1A2A3A;
            tile.fillRect(new Rectangle(i * 32, 0, 1, 128), c);
            tile.fillRect(new Rectangle(0, i * 32, 128, 1), c);
        }
        grid = new FlxBackdrop(tile);
        grid.cameras = [camGame];
        add(grid);

        stageLayer = new FlxGroup();
        stageLayer.cameras = [camGame];
        stageLayer.visible = stageLayer.active = false;
        add(stageLayer);
        camFollow = new FlxObject(0, 0, 1, 1);
        add(camFollow);
        camGame.follow(camFollow);
        ghostAnim = new CharacterAtlasGhost();
        ghostAnim.cameras = [camGame];
        ghostAnim.visible = false;
        ghostAnim.alpha = 0.38;
        add(ghostAnim);

        loadCharDropDown();
        buildUI();
        createMarkers();
        if (!loadChar("bf") && charList.length > 0) loadChar(charList[0]);
        editorReady = true;
        super.create();
    }

    function hud<T:flixel.FlxBasic>(item:T, ?group:FlxGroup):T {
        item.cameras = [camHUD];
        if (group == null) add(item); else group.add(item);
        return item;
    }

    function box(x:Float, y:Float, w:Int, h:Int, fill:Int = Theme.PANEL, ?group:FlxGroup):FlxSprite {
        return hud(Theme.box(x, y, Std.int(Math.max(1, w)), Std.int(Math.max(1, h)), fill), group);
    }

    function label(x:Float, y:Float, w:Float, value:String, size:Int = 14, color:Int = Theme.TEXT,
        ?group:FlxGroup, align:String = "left"):FlxText {
        var t = Theme.text(x, y, Math.max(1, w), value, size, color, align);
        t.wordWrap = false;
        return hud(t, group);
    }

    function button(x:Float, y:Float, w:Int, h:Int, value:String, cb:Void->Void,
        ?group:FlxGroup, kind:String = "normal", size:Int = 13):FlxButton {
        return hud(Theme.button(x, y, w, h, value, function() {
            if (leaving || _file != null || system.StateTransition.isBusy()) return;
            cb();
        }, kind, size), group);
    }

    function input(x:Float, y:Float, w:Int, value:String, ?group:FlxGroup):FlxUIInputText {
        var f = Theme.input(x, y, w, value, 15);
        #if desktop
        f.focusGained = function() FlxG.stage.window.textInputEnabled = true;
        #end
        allInputs.push(f);
        return hud(f, group);
    }

    function field(x:Int, y:Int, w:Int, caption:String, value:String, group:FlxGroup):FlxUIInputText {
        label(x, y, w, caption, 12, Theme.MUTED, group);
        return input(x, y + 20, w, value, group);
    }

    function fit(value:String, width:Float, size:Int):String {
        if (value == null) return "";
        var length = Std.int(Math.max(1, (width - 4) / (size * 0.66)));
        return value.length <= length ? value : value.substr(0, Std.int(Math.max(1, length - 3))) + "...";
    }

    function buildUI():Void {
        box(0, 0, FlxG.width, panelY - 6, Theme.BG);
        label(18, 12, 340, "CHARACTER EDITOR", 26, Theme.ACCENT);
        titleText = label(356, 18, FlxG.width - 710, "", 18, Theme.TEXT);
        var saveX = FlxG.width - 330;
        button(saveX, 10, 112, 34, "Save JSON", function() saveCharacter("json"), null, "primary");
        button(saveX + 120, 10, 98, 34, "Save TXT", function() saveCharacter("txt"));
        button(saveX + 226, 10, 94, 34, "ESC Back", requestExit);

        // Browsing list: only visible rows exist, regardless of mod size.
        box(10, panelY, leftW, bottomY - panelY);
        var leftHalf = Std.int((leftW - 26) / 2);
        charListButton = button(18, panelY + 10, leftHalf, 30, "Characters", function() setBrowser(true));
        animListButton = button(24 + leftHalf, panelY + 10, leftHalf, 30, "Animations", function() setBrowser(false));
        searchText = input(21, panelY + 52, leftW - 22, "");
        label(20, panelY + 76, leftW - 20, "SEARCH / FILTER", 11, Theme.MUTED);
        listTitle = label(20, panelY + 97, leftW - 20, "ANIMATIONS", 15, Theme.ACCENT);
        var rowTop = panelY + 125;
        var count = Std.int(Math.max(1, (bottomY - rowTop - 43) / 40));
        for (i in 0...count) {
            var y = rowTop + i * 40;
            rows.push({
                bg:hud(new FlxSprite(18, y).makeGraphic(leftW - 16, 36, FlxColor.WHITE)),
                stripe:hud(new FlxSprite(19, y + 1).makeGraphic(3, 34, Theme.ACCENT)),
                name:label(26, y + 1, leftW - 35, "", 15),
                meta:label(26, y + 19, leftW - 35, "", 11, Theme.MUTED),
                index:-1
            });
        }
        listCount = label(20, bottomY - 34, leftW - 20, "", 12, Theme.MUTED, null, "center");

        // The middle camera fills this hole; HUD never draws an opaque panel over it.
        box(viewX, panelY, viewW, 38);
        var small = Std.int((viewW - 32) / 4);
        stageButton = button(viewX + 4, panelY + 4, small, 30, "Grid", toggleStage);
        playerButton = button(viewX + 10 + small, panelY + 4, small, 30, "Opponent", togglePlayer);
        markerButton = button(viewX + 16 + small * 2, panelY + 4, small, 30, "Markers ON", toggleMarkers);
        ghostButton = button(viewX + 22 + small * 3, panelY + 4, small, 30, "Ghost", toggleGhost);

        var transportY = viewY + viewH + 5;
        box(viewX, transportY, viewW, bottomY - transportY);
        frameText = label(viewX + 10, transportY + 3, viewW - 20, "NO ANIMATION", 13, Theme.ACCENT);
        progressBack = box(viewX + 10, transportY + 25, viewW - 20, 8, Theme.BG);
        progressFill = hud(new FlxSprite(progressBack.x + 1, progressBack.y + 1).makeGraphic(1, 6, Theme.ACCENT));
        progressFill.origin.set(0, 0);
        var controlWidth = Std.int((viewW - 38) / 7);
        var controlY = transportY + 40;
        button(viewX + 7, controlY, controlWidth, 28, viewW < 540 ? "-1" : "- Frame", function() stepFrame(-1));
        playButton = button(viewX + 11 + controlWidth, controlY, controlWidth, 28, "Pause", togglePause);
        button(viewX + 15 + controlWidth * 2, controlY, controlWidth, 28, viewW < 540 ? "+1" : "+ Frame", function() stepFrame(1));
        repeatButton = button(viewX + 19 + controlWidth * 3, controlY, controlWidth, 28, viewW < 540 ? "Once" : "Repeat OFF", toggleRepeat);
        button(viewX + 23 + controlWidth * 4, controlY, controlWidth, 28, "-", function() setZoom(camGame.zoom / 1.15));
        button(viewX + 27 + controlWidth * 5, controlY, controlWidth, 28, "+", function() setZoom(camGame.zoom * 1.15));
        button(viewX + 31 + controlWidth * 6, controlY, controlWidth, 28, "Fit", fitCharacter);
        zoomText = label(viewX + 7, transportY + 74, viewW - 14, "", 12, Theme.MUTED);
        offsetText = label(viewX + 7, transportY + 74, viewW - 14, "", 12, Theme.ACCENT, null, "right");

        box(rightX, panelY, rightW, bottomY - panelY);
        var half = Std.int((rightW - 26) / 2);
        charTabButton = button(rightX + 8, panelY + 10, half, 30, "Character", function() setInspector(false));
        animTabButton = button(rightX + 14 + half, panelY + 10, half, 30, "Animation", function() setInspector(true));
        charPanel = new FlxGroup();
        animPanel = new FlxGroup();
        add(charPanel);
        add(animPanel);
        buildCharacterPanel();
        buildAnimationPanel();
        setInspector(false);

        box(0, bottomY + 5, FlxG.width, FlxG.height - bottomY - 5, Theme.BG);
        statusText = label(14, bottomY + 13, FlxG.width * 0.45, "Ready", 13, Theme.ACCENT);
        label(FlxG.width * 0.48, bottomY + 13, FlxG.width * 0.52 - 14,
            "W/S Anim  /  SPACE Replay  /  Arrows Offset  /  Ctrl+Z Undo", 12, Theme.MUTED, null, "right");
        buildConfirmation();
        setBrowser(false);
    }

    function buildCharacterPanel():Void {
        var x = rightX + 14;
        var w = rightW - 28;
        var half = Std.int((w - 10) / 2);
        var y = panelY + 53;
        label(x, y, w, "CHARACTER PROPERTIES", 17, Theme.ACCENT, charPanel);
        imageInputText = field(x, y + 30, w, "SPRITE PATH", "", charPanel);
        healthIconInputText = field(x, y + 87, w - 76, "HEALTH ICON", "", charPanel);
        healthIcon = new FlxSprite().makeGraphic(64, 64, Theme.SURFACE);
        healthIcon.setPosition(x + w - 66, y + 72);
        hud(healthIcon, charPanel);
        scaleInput = field(x, y + 145, half, "SCALE", "1", charPanel);
        singInput = field(x + half + 10, y + 145, half, "SING DURATION", "4", charPanel);
        posXInput = field(x, y + 202, half, "POSITION X", "0", charPanel);
        posYInput = field(x + half + 10, y + 202, half, "POSITION Y", "0", charPanel);
        camXInput = field(x, y + 259, half, "CAMERA X", "0", charPanel);
        camYInput = field(x + half + 10, y + 259, half, "CAMERA Y", "0", charPanel);
        flipButton = button(x, y + 322, half, 30, "Flip X: OFF", function() {
            draftFlip = !draftFlip; updateDraftButtons();
        }, charPanel);
        aaButton = button(x + half + 10, y + 322, half, 30, "AA: ON", function() {
            draftAA = !draftAA; updateDraftButtons();
        }, charPanel);
        button(x, y + 365, w, 34, "Apply Properties", applyProperties, charPanel, "primary");
        var third = Std.int((w - 12) / 3);
        button(x, y + 408, third, 30, "Undo", undo, charPanel);
        button(x + third + 6, y + 408, third, 30, "Redo", redo, charPanel);
        button(x + (third + 6) * 2, y + 408, third, 30, "Reset Form", function() { syncProperties(); updateTitle(); }, charPanel);
        label(x, y + 448, w, "Apply edits before saving.", 12, Theme.MUTED, charPanel);
    }

    function buildAnimationPanel():Void {
        var x = rightX + 14;
        var w = rightW - 28;
        var half = Std.int((w - 10) / 2);
        var y = panelY + 53;
        label(x, y, w, "ANIMATION PROPERTIES", 17, Theme.ACCENT, animPanel);
        animationInputText = field(x, y + 30, w, "ANIMATION NAME", "", animPanel);
        animationNameInputText = field(x, y + 87, w, "ATLAS FRAME PREFIX", "", animPanel);
        animationIndicesInputText = field(x, y + 144, w, "FRAME INDICES (OPTIONAL)", "", animPanel);
        fpsInput = field(x, y + 201, half, "FPS", "24", animPanel);
        loopButton = button(x + half + 10, y + 220, half, 28, "Loop: OFF", function() {
            draftLoop = !draftLoop; updateDraftButtons();
        }, animPanel);
        offsetXInput = field(x, y + 258, half, "OFFSET X", "0", animPanel);
        offsetYInput = field(x + half + 10, y + 258, half, "OFFSET Y", "0", animPanel);
        button(x, y + 318, w, 34, "Apply Animation", applyAnimation, animPanel, "primary");
        button(x, y + 362, half, 30, "New", newAnimation, animPanel);
        button(x + half + 10, y + 362, half, 30, "Duplicate", duplicateAnimation, animPanel);
        button(x, y + 403, half, 30, "Delete Selected", deleteAnimation, animPanel, "danger");
        button(x + half + 10, y + 403, half, 30, "Reset Form", function() { syncAnimation(); updateTitle(); }, animPanel);
        label(x, y + 443, w, "Arrows: 1px / Shift: 10px", 12, Theme.MUTED, animPanel);
        label(x, y + 465, w, "Apply edits before saving.", 12, Theme.MUTED, animPanel);
    }

    function setInspector(animation:Bool):Void {
        clearFocus();
        inspectorMode = animation;
        charPanel.visible = charPanel.active = !animation;
        animPanel.visible = animPanel.active = animation;
        charTabButton.label.color = animation ? Theme.TEXT : Theme.ACCENT;
        animTabButton.label.color = animation ? Theme.ACCENT : Theme.TEXT;
    }

    function setBrowser(characters:Bool):Void {
        browserMode = characters;
        firstRow = 0;
        searchText.text = "";
        searchLast = "";
        listTitle.text = characters ? "CHARACTERS" : "ANIMATIONS";
        charListButton.label.color = characters ? Theme.ACCENT : Theme.TEXT;
        animListButton.label.color = characters ? Theme.TEXT : Theme.ACCENT;
        rebuildFilter();
    }

    function rebuildFilter():Void {
        filtered = [];
        var query = searchText.text.trim().toLowerCase();
        if (browserMode) {
            for (i in 0...charList.length) if (charList[i].toLowerCase().indexOf(query) != -1) filtered.push(i);
        } else if (char != null) {
            for (i in 0...char.animationsArray.length)
                if (char.animationsArray[i].anim.toLowerCase().indexOf(query) != -1) filtered.push(i);
        }
        renderRows();
    }

    function renderRows():Void {
        firstRow = Std.int(Math.max(0, Math.min(firstRow, filtered.length - rows.length)));
        for (i in 0...rows.length) {
            var row = rows[i];
            var valid = firstRow + i < filtered.length;
            row.bg.visible = row.name.visible = row.meta.visible = valid;
            row.index = valid ? filtered[firstRow + i] : -1;
            row.stripe.visible = false;
            if (!valid) continue;
            var name:String;
            var meta:String;
            var selected:Bool;
            if (browserMode) {
                name = charList[row.index];
                meta = name == characterToAdd ? "CURRENT CHARACTER" : "Click to load";
                selected = name == characterToAdd;
            } else {
                var a = char.animationsArray[row.index];
                name = a.anim;
                meta = "X " + a.offsets[0] + "   Y " + a.offsets[1] + "  /  " + a.fps + "fps";
                selected = row.index == curAnim;
            }
            row.bg.color = selected ? 0xFF24464F : Theme.SURFACE;
            row.stripe.visible = selected;
            row.name.color = selected ? Theme.ACCENT : Theme.TEXT;
            row.name.text = fit(name, row.name.fieldWidth, 15);
            row.meta.text = fit(meta, row.meta.fieldWidth, 11);
        }
        listCount.text = filtered.length == 0 ? "No results" :
            (firstRow + 1) + "-" + Std.int(Math.min(firstRow + rows.length, filtered.length)) + " / " + filtered.length;
    }

    function scrollToSelection():Void {
        if (browserMode) return;
        var position = filtered.indexOf(curAnim);
        if (position < 0) return;
        if (position < firstRow) firstRow = position;
        if (position >= firstRow + rows.length) firstRow = position - rows.length + 1;
        renderRows();
    }

    function createMarkers():Void {
        var pixels = new BitmapData(25, 25, true, 0);
        pixels.fillRect(new Rectangle(11, 0, 3, 25), FlxColor.WHITE);
        pixels.fillRect(new Rectangle(0, 11, 25, 3), FlxColor.WHITE);
        pixels.fillRect(new Rectangle(8, 8, 9, 9), Theme.BG);
        pixels.fillRect(new Rectangle(11, 11, 3, 3), FlxColor.WHITE);
        camFolPoint = new FlxSprite().loadGraphic(pixels);
        camFolPoint.cameras = [camGame];
        camFolPoint.color = Theme.ACCENT;
        originPoint = new FlxSprite().loadGraphic(pixels);
        originPoint.color = Theme.EVENT;
        originPoint.cameras = [camGame];
        add(originPoint);
        add(camFolPoint);
    }

    function loadCharDropDown():Void {
        var found:Map<String, Bool> = new Map();
        #if sys
        for (mod in ModPaths.getModFolders()) if (mod.enabled) {
            var folder = ModPaths.modPath(mod.folder, "data/characters");
            if (ModPaths.isDirectory(folder))
                for (file in ModPaths.readDirectory(folder)) {
                    var path = ModPaths.modPath(mod.folder, "data/characters/" + file);
                    if (!ModPaths.isDirectory(path)) collectCharacter(file, found);
                }
        }
        var folder = Paths.getPreloadPath("data/characters/");
        if (sys.FileSystem.exists(folder)) for (file in sys.FileSystem.readDirectory(folder))
            if (!sys.FileSystem.isDirectory(haxe.io.Path.join([folder, file]))) collectCharacter(file, found);
        charList = [for (name in found.keys()) name];
        #else
        charList = CoolUtil.coolTextFile(Paths.txt("characterList"));
        #end
        if (charList.indexOf("bf") < 0) charList.push("bf");
        charList.sort(function(a,b) return Reflect.compare(a.toLowerCase(), b.toLowerCase()));
    }

    function collectCharacter(file:String, found:Map<String, Bool>):Void {
        var lower = file.toLowerCase();
        if (lower == "github-moment.txt") return;
        if (lower.endsWith(".json")) found.set(file.substr(0, file.length - 5), true);
        else if (lower.endsWith(".txt")) found.set(file.substr(0, file.length - 4), true);
    }

    function loadChar(id:String):Bool {
        Logger.debug("Loading character: " + id);
        var next:Character = null;
        try {
            // No gameplay-specific dances, Tankman song lookup, or Pico mapping.
            next = new Character(0, 0, id, false, true);
            if (next.frames == null || next.frames.frames.length == 0) throw "Missing sprite atlas";
            if (next.animationsArray == null) next.animationsArray = [];
            for (a in next.animationsArray) normalizeAnim(a);
            if (next.characterOffset == null || next.characterOffset.length < 2) next.characterOffset = [0,0];
            if (next.cameraOffset == null || next.cameraOffset.length < 2) next.cameraOffset = [0,0];
        } catch (error:Dynamic) {
            if (next != null) next.destroy();
            message("Cannot load " + id + ": " + Std.string(error), true);
            return false;
        }

        clearGhost();
        if (char != null) { remove(char, true); char.destroy(); }
        char = next;
        char.cameras = [camGame];
        // Insert below both guide markers, above the ghost.
        insert(Std.int(members.indexOf(originPoint)), char);
        characterToAdd = id;
        previewPlayer = id.startsWith("bf");
        playerButton.label.text = previewPlayer ? "Player" : "Opponent";
        char.isPlayer = previewPlayer;
        char.flipX = char.originalFlipX != previewPlayer;
        previewPaused = false;
        curAnim = -1;
        positionCharacter();
        for (i in 0...char.animationsArray.length) {
            if (canPlay(char.animationsArray[i].anim)) { curAnim = i; break; }
        }
        if (curAnim >= 0) playSelected(true);
        undoStack = [];
        redoStack = [];
        savedSnapshot = snapshot();
        syncProperties();
        syncAnimation();
        fitCharacter();
        setBrowser(false);
        updateTitle();
        Logger.success("Character ready: " + id + " | animations=" + char.animationsArray.length
            + " | format=" + (char.adobeAtlas != null ? "Adobe Animate" : "sprite atlas"));
        message("Loaded " + id + (char.adobeAtlas != null ? " / Adobe Animate" : ""));
        return true;
    }

    function normalizeAnim(a:AnimStuff):Void {
        if (a.indices == null) a.indices = [];
        if (a.offsets == null || a.offsets.length < 2) a.offsets = [0,0];
    }

    function positionCharacter():Void {
        if (char == null) return;
        char.setPosition(100 + char.characterOffset[0], char.characterOffset[1]);
        updateCamPointPos();
    }

    function updateCamPointPos():Void {
        if (char == null || camFolPoint == null) return;
        var mx = char.x + char.width / 2;
        var my = char.y + char.height / 2;
        camFolPoint.setPosition(mx + (previewPlayer ? -100 : 150) + char.cameraOffset[0] - 12,
            my - 100 + char.cameraOffset[1] - 12);
        originPoint.setPosition(char.x - 12, char.y - 12);
        camFolPoint.visible = originPoint.visible = showMarkers;
    }

    function setZoom(value:Float):Void {
        camGame.zoom = Math.max(0.1, Math.min(4, value));
    }

    function fitCharacter():Void {
        if (char == null) return;
        var w = Math.max(1, char.frameWidth * Math.abs(char.scale.x));
        var h = Math.max(1, char.frameHeight * Math.abs(char.scale.y));
        setZoom(Math.min((viewW - 76) / w, (viewH - 80) / h));
        // Flixel offsets are subtracted before rendering; center the visible pose.
        camFollow.setPosition(char.x - char.offset.x + w / 2, char.y - char.offset.y + h / 2);
        var p = FlxPoint.get(camFollow.x, camFollow.y);
        camGame.focusOn(p);
        p.put();
    }

    function togglePlayer():Void {
        if (char == null) return;
        previewPlayer = !previewPlayer;
        char.isPlayer = previewPlayer;
        // Edit raw animation names; player preview changes orientation and camera target only.
        char.flipX = char.originalFlipX != previewPlayer;
        playerButton.label.text = previewPlayer ? "Player" : "Opponent";
        clearGhost();
        updateCamPointPos();
    }

    function toggleMarkers():Void {
        showMarkers = !showMarkers;
        markerButton.label.text = showMarkers ? "Markers ON" : "Markers OFF";
        updateCamPointPos();
    }

    function toggleStage():Void {
        if (!stageLoaded) {
            try {
                for (entry in [
                    {name:"stageback", x:-600, y:-200},
                    {name:"stagefront", x:-650, y:600},
                    {name:"stagecurtains", x:-500, y:-300}
                ]) {
                    var s = new FlxSprite(entry.x, entry.y).loadGraphic(Paths.image(entry.name, "shared"));
                    s.cameras = [camGame];
                    s.antialiasing = true;
                    s.active = false;
                    stageLayer.add(s);
                }
                stageLoaded = true;
            } catch (e:Dynamic) {
                for (member in stageLayer.members) if (member != null) member.destroy();
                stageLayer.clear();
                message("Stage preview assets unavailable", true);
                return;
            }
        }
        stageVisible = !stageVisible;
        stageLayer.visible = stageVisible;
        grid.visible = !stageVisible;
        stageButton.label.text = stageVisible ? "Stage" : "Grid";
    }

    function toggleGhost():Void {
        if (ghostAnim.visible) { clearGhost(); return; }
        if (char == null || char.animation.curAnim == null) return;
        ghostAnim.atlasRenderer = char.adobeAtlas;
        ghostAnim.frames = char.frames;
        ghostAnim.animation.copyFrom(char.animation);
        ghostAnim.animation.play(char.animation.curAnim.name, true, false, char.animation.curAnim.curFrame);
        ghostAnim.animation.pause();
        ghostAnim.setPosition(char.x, char.y);
        ghostAnim.scale.copyFrom(char.scale);
        ghostAnim.updateHitbox();
        ghostAnim.offset.copyFrom(char.offset);
        ghostAnim.origin.copyFrom(char.origin);
        ghostAnim.flipX = char.flipX;
        ghostAnim.antialiasing = char.antialiasing;
        ghostAnim.visible = true;
        ghostButton.label.text = "Clear Ghost";
    }

    function clearGhost():Void {
        if (ghostAnim != null) {
            ghostAnim.visible = false;
            ghostAnim.atlasRenderer = null;
        }
        if (ghostButton != null) ghostButton.label.text = "Ghost";
    }

    function canPlay(name:String):Bool {
        var a = char.animation.getByName(name);
        return a != null && a.frames != null && a.frames.length > 0;
    }

    function selectAnimation(index:Int, openInspector:Bool = false):Void {
        if (char == null || index < 0 || index >= char.animationsArray.length) return;
        if (animationDraft()) {
            message("Apply animation edits first, or click Reset Form", true);
            return;
        }
        curAnim = index;
        playSelected(true);
        syncAnimation();
        scrollToSelection();
        if (openInspector) setInspector(true);
    }

    function playSelected(force:Bool = true):Void {
        if (char == null || curAnim < 0 || curAnim >= char.animationsArray.length) return;
        var name = char.animationsArray[curAnim].anim;
        if (!canPlay(name)) {
            previewPaused = true;
            char.animation.pause();
            message("No atlas frames for " + name, true);
            return;
        }
        char.playAnim(name, force);
        if (previewPaused) char.animation.pause();
        updateCamPointPos();
    }

    function togglePause():Void {
        if (char == null || char.animation.curAnim == null) return;
        previewPaused = !previewPaused;
        if (previewPaused) char.animation.pause();
        else {
            if (char.animation.curAnim.finished) playSelected(true);
            else char.animation.resume();
        }
    }

    function toggleRepeat():Void { previewRepeat = !previewRepeat; }

    function stepFrame(delta:Int):Void {
        if (char == null || char.animation.curAnim == null) return;
        previewPaused = true;
        char.animation.pause();
        var a = char.animation.curAnim;
        a.curFrame = Std.int(Math.max(0, Math.min(a.frames.length - 1, a.curFrame + delta)));
    }

    function seekFrame(progress:Float):Void {
        if (char == null || char.animation.curAnim == null) return;
        previewPaused = true;
        char.animation.pause();
        var a = char.animation.curAnim;
        a.curFrame = Std.int(Math.round(Math.max(0, Math.min(1, progress)) * (a.frames.length - 1)));
    }

    function currentData():CharJson {
        var data:CharJson = {
            animations: char.animationsArray,
            spritePath: char.imageFile,
            healthIcon: char.healthIcon,
            scale: char.jsonScale,
            singDuration: char.singDuration,
            characterOffset: char.characterOffset,
            cameraOffset: char.cameraOffset,
            flipX: char.originalFlipX,
            antialiasing: char.antialiasing
        };
        if (char.atlasType != null) data.atlasType = char.atlasType;
        if (char.adobeAtlas != null && char.atlasSize != null) data.atlasSize = char.atlasSize.copy();
        return data;
    }

    function snapshot():String { return char == null ? "" : haxe.Json.stringify(currentData()); }

    function recordUndo():Void {
        if (char == null) return;
        undoStack.push(snapshot());
        if (undoStack.length > 64) undoStack.shift();
        redoStack = [];
    }

    function undo():Void {
        if (char == null || undoStack.length == 0) return;
        if (propertiesDraft() || animationDraft()) { message("Apply or reset draft changes first", true); return; }
        var old = snapshot();
        var target = undoStack[undoStack.length - 1];
        if (restoreSnapshot(target)) {
            undoStack.pop();
            redoStack.push(old);
            message("Undo");
        }
    }

    function redo():Void {
        if (char == null || redoStack.length == 0) return;
        if (propertiesDraft() || animationDraft()) { message("Apply or reset draft changes first", true); return; }
        var old = snapshot();
        var target = redoStack[redoStack.length - 1];
        if (restoreSnapshot(target)) {
            redoStack.pop();
            undoStack.push(old);
            message("Redo");
        }
    }

    function restoreSnapshot(value:String):Bool {
        try {
            var data:CharJson = cast haxe.Json.parse(value);
            var same = data.spritePath == char.imageFile && data.atlasType == char.atlasType
                && haxe.Json.stringify(data.atlasSize) == haxe.Json.stringify(char.atlasSize);
            var graphic:CharacterGraphic = same ? {frames:cast char.frames, adobe:char.adobeAtlas, format:char.atlasType}
                : Character.prepareGraphic(data.spritePath, data.atlasType, data.atlasSize);
            var selected = curAnim >= 0 && curAnim < char.animationsArray.length ? char.animationsArray[curAnim].anim : null;
            applyData(data, graphic);
            curAnim = indexOfAnim(selected);
            if (curAnim < 0 && char.animationsArray.length > 0) curAnim = 0;
            playSelected(true);
            syncProperties();
            syncAnimation();
            rebuildFilter();
            scrollToSelection();
            updateCamPointPos();
            updateTitle();
            return true;
        } catch (e:Dynamic) {
            message("Cannot restore: " + Std.string(e), true);
            return false;
        }
    }

    function indexOfAnim(name:String):Int {
        if (char == null || name == null) return -1;
        for (i in 0...char.animationsArray.length) if (char.animationsArray[i].anim == name) return i;
        return -1;
    }

    function applyData(data:CharJson, graphic:CharacterGraphic):Void {
        clearGhost();
        for (a in char.animationsArray) if (char.animation.getByName(a.anim) != null) char.animation.remove(a.anim);
        char.setCharacterGraphic(graphic);
        char.animOffsets = new Map();
        char.animationsArray = data.animations;
        for (a in data.animations) {
            normalizeAnim(a);
            installAnimation(a);
        }
        applyCharacterProperties(data);
    }

    function applyCharacterProperties(data:CharJson):Void {
        char.imageFile = data.spritePath;
        char.atlasSize = data.atlasSize;
        char.healthIcon = data.healthIcon;
        char.jsonScale = data.scale;
        char.singDuration = data.singDuration;
        char.characterOffset = data.characterOffset;
        char.cameraOffset = data.cameraOffset;
        char.originalFlipX = data.flipX;
        char.flipX = data.flipX != previewPlayer;
        char.antialiasing = data.antialiasing;
        char.goofyAntialiasing = data.antialiasing;
        char.scale.set(data.scale, data.scale);
        char.updateHitbox();
        if (char.animation.curAnim != null) {
            var offsets = char.animOffsets.get(char.animation.curAnim.name);
            if (offsets != null) char.offset.set(offsets[0], offsets[1]);
        }
        positionCharacter();
    }

    function installAnimation(a:AnimStuff):Void {
        char.addOffset(a.anim, a.offsets[0], a.offsets[1]);
        // A newly chosen atlas may use different prefixes. Keep the saved
        // metadata editable, but do not attempt to index missing frames.
        var matches = countFrames(a.name);
        if (matches == 0) return;
        for (index in a.indices) if (index < 0 || index >= matches) return;
        char.installCharacterAnimation(a);
    }

    function countFrames(prefix:String):Int {
        return char.countAnimationFrames(prefix);
    }

    function validNumber(field:FlxInputText, min:Float, max:Float, integer:Bool = false):Float {
        var raw = field.text.trim();
        var pattern = ~/^-?[0-9]+(\.[0-9]+)?$/;
        var n = Std.parseFloat(raw);
        if (!pattern.match(raw) || Math.isNaN(n) || n < min || n > max || (integer && n != Math.floor(n)))
            throw "Invalid value: " + raw;
        return n;
    }

    function syncProperties():Void {
        if (char == null) return;
        imageInputText.text = char.imageFile;
        healthIconInputText.text = char.healthIcon;
        scaleInput.text = Std.string(char.jsonScale);
        singInput.text = Std.string(char.singDuration);
        posXInput.text = Std.string(char.characterOffset[0]);
        posYInput.text = Std.string(char.characterOffset[1]);
        camXInput.text = Std.string(char.cameraOffset[0]);
        camYInput.text = Std.string(char.cameraOffset[1]);
        draftFlip = char.originalFlipX;
        draftAA = char.antialiasing;
        updateDraftButtons();
        refreshIcon(char.healthIcon);
    }

    function refreshIcon(name:String):Void {
        if (loadedIcon == name) return;
        try {
            var key = "icons/icon-" + name;
            var exists = Assets.exists(Paths.file("images/" + key + ".png", IMAGE));
            #if sys
            exists = exists || ModPaths.exists(ModPaths.modFolder("images/" + key + ".png"));
            #end
            healthIcon.loadGraphic(Paths.image(exists ? key : "icons/icon-face"), true, 150, 150);
            healthIcon.setGraphicSize(64, 64);
            healthIcon.updateHitbox();
            loadedIcon = name;
        } catch (e:Dynamic) {
            healthIcon.makeGraphic(64, 64, Theme.SURFACE);
            loadedIcon = null;
            Logger.log("Warn: icon preview unavailable: " + name);
        }
    }

    function updateDraftButtons():Void {
        flipButton.label.text = "Flip X: " + (draftFlip ? "ON" : "OFF");
        aaButton.label.text = "AA: " + (draftAA ? "ON" : "OFF");
        loopButton.label.text = "Loop: " + (draftLoop ? "ON" : "OFF");
    }

    function applyProperties():Void {
        if (char == null) return;
        try {
            var data:CharJson = cast haxe.Json.parse(snapshot());
            data.spritePath = imageInputText.text.trim();
            data.healthIcon = healthIconInputText.text.trim();
            if (data.spritePath == "" || data.healthIcon == "") throw "Sprite path and icon cannot be empty";
            data.scale = validNumber(scaleInput, 0.01, 20);
            data.singDuration = validNumber(singInput, 0, 100);
            data.characterOffset = [validNumber(posXInput,-50000,50000), validNumber(posYInput,-50000,50000)];
            data.cameraOffset = [validNumber(camXInput,-50000,50000), validNumber(camYInput,-50000,50000)];
            data.flipX = draftFlip;
            data.antialiasing = draftAA;
            var atlasChanged = data.spritePath != char.imageFile;
            // Changing the path can switch between classic and Adobe atlases.
            if (atlasChanged) { data.atlasType = null; data.atlasSize = null; }
            var graphic:CharacterGraphic = atlasChanged ? Character.prepareGraphic(data.spritePath)
                : {frames:cast char.frames, adobe:char.adobeAtlas, format:char.atlasType};
            if (haxe.Json.stringify(data) != snapshot()) recordUndo();
            if (atlasChanged) {
                applyData(data, graphic);
                playSelected(true);
            } else {
                clearGhost();
                applyCharacterProperties(data);
            }
            syncProperties();
            updateTitle();
            message("Character properties applied");
        } catch (e:Dynamic) { message(Std.string(e), true); }
    }

    function syncAnimation():Void {
        if (char == null || curAnim < 0 || curAnim >= char.animationsArray.length) {
            newAnimation();
            return;
        }
        var a = char.animationsArray[curAnim];
        normalizeAnim(a);
        originalAnimName = a.anim;
        animationInputText.text = a.anim;
        animationNameInputText.text = a.name;
        animationIndicesInputText.text = a.indices.join(", ");
        fpsInput.text = Std.string(a.fps);
        offsetXInput.text = Std.string(a.offsets[0]);
        offsetYInput.text = Std.string(a.offsets[1]);
        draftLoop = a.loop;
        updateDraftButtons();
    }

    function newAnimation():Void {
        originalAnimName = null;
        animationInputText.text = animationNameInputText.text = animationIndicesInputText.text = "";
        fpsInput.text = "24";
        offsetXInput.text = offsetYInput.text = "0";
        draftLoop = false;
        updateDraftButtons();
    }

    function duplicateAnimation():Void {
        if (char == null || curAnim < 0 || curAnim >= char.animationsArray.length) return;
        syncAnimation();
        originalAnimName = null;
        var base = animationInputText.text + "-copy";
        var name = base;
        var count = 2;
        while (indexOfAnim(name) >= 0) { name = base + count; count++; }
        animationInputText.text = name;
        message("Change the name or prefix, then Apply Animation");
    }

    function readIndices():Array<Int> {
        var result:Array<Int> = [];
        var raw = animationIndicesInputText.text.trim();
        if (raw == "") return result;
        for (token in ~/[,\s]+/g.split(raw)) {
            if (token == "") continue;
            var pattern = ~/^[0-9]+$/;
            if (!pattern.match(token)) throw "Invalid frame index: " + token;
            var index = Std.parseInt(token);
            if (index == null || index < 0 || index > 100000) throw "Invalid frame index: " + token;
            result.push(index);
        }
        return result;
    }

    function applyAnimation():Void {
        if (char == null) return;
        try {
            var a:AnimStuff = {
                anim: animationInputText.text.trim(),
                name: animationNameInputText.text.trim(),
                fps: Std.int(validNumber(fpsInput, 1, 240, true)),
                loop: draftLoop,
                offsets: [Std.int(validNumber(offsetXInput,-50000,50000,true)), Std.int(validNumber(offsetYInput,-50000,50000,true))],
                indices: readIndices()
            };
            if (a.anim == "" || a.name == "") throw "Enter animation name and atlas prefix / label / symbol";
            var oldIndex = indexOfAnim(originalAnimName);
            var duplicate = indexOfAnim(a.anim);
            if (duplicate >= 0 && duplicate != oldIndex) throw "Animation already exists";
            var matches = countFrames(a.name);
            if (matches == 0) throw "No frames match the atlas prefix / label / symbol";
            for (i in a.indices) if (i >= matches) throw "Frame index " + i + " is outside prefix (" + matches + " frames)";
            recordUndo();
            if (oldIndex >= 0) {
                var old = char.animationsArray[oldIndex];
                char.animation.remove(old.anim);
                char.animOffsets.remove(old.anim);
                char.animationsArray[oldIndex] = a;
                curAnim = oldIndex;
            } else {
                char.animationsArray.push(a);
                curAnim = char.animationsArray.length - 1;
            }
            installAnimation(a);
            playSelected(true);
            syncAnimation();
            rebuildFilter();
            scrollToSelection();
            updateTitle();
            message("Applied " + a.anim);
        } catch (e:Dynamic) { message(Std.string(e), true); }
    }

    function deleteAnimation():Void {
        if (char == null || curAnim < 0 || curAnim >= char.animationsArray.length) return;
        if (animationDraft()) { message("Apply or reset animation edits first", true); return; }
        var a = char.animationsArray[curAnim];
        recordUndo();
        char.animation.remove(a.anim);
        char.animOffsets.remove(a.anim);
        char.animationsArray.splice(curAnim, 1);
        curAnim = Std.int(Math.min(curAnim, char.animationsArray.length - 1));
        playSelected(true);
        syncAnimation();
        rebuildFilter();
        scrollToSelection();
        updateTitle();
        message("Deleted " + a.anim + " (Ctrl+Z to undo)");
    }

    function nudgeOffset(dx:Int, dy:Int, first:Bool):Void {
        if (char == null || curAnim < 0 || curAnim >= char.animationsArray.length) return;
        var a = char.animationsArray[curAnim];
        if (first) recordUndo();
        a.offsets[0] += dx;
        a.offsets[1] += dy;
        char.addOffset(a.anim, a.offsets[0], a.offsets[1]);
        if (char.animation.curAnim != null && char.animation.curAnim.name == a.anim)
            char.offset.set(a.offsets[0], a.offsets[1]);
        // Do not reload the sprite or restart animation on every pixel change.
        if (originalAnimName == a.anim) {
            offsetXInput.text = Std.string(a.offsets[0]);
            offsetYInput.text = Std.string(a.offsets[1]);
        }
        renderRows();
        updateTitle();
    }

    function handleOffsetKeys(elapsed:Float):Void {
        if (animationDraft()) { offsetHoldKey = -1; return; }
        var key = FlxG.keys.pressed.LEFT ? 0 : (FlxG.keys.pressed.RIGHT ? 1 :
            (FlxG.keys.pressed.UP ? 2 : (FlxG.keys.pressed.DOWN ? 3 : -1)));
        if (key < 0) { offsetHoldKey = -1; return; }
        var first = key != offsetHoldKey;
        if (first) { offsetHoldKey = key; holdTime = 0; repeatTime = 0; }
        else { holdTime += elapsed; repeatTime += elapsed; }
        if (first || (holdTime >= 0.28 && repeatTime >= 0.045)) {
            repeatTime = 0;
            var step = FlxG.keys.pressed.SHIFT ? 10 : 1;
            nudgeOffset(key == 0 ? step : (key == 1 ? -step : 0),
                key == 2 ? step : (key == 3 ? -step : 0), first);
        }
    }

    function propertiesDraft():Bool {
        if (char == null) return false;
        return imageInputText.text.trim() != char.imageFile || healthIconInputText.text.trim() != char.healthIcon
            || Std.parseFloat(scaleInput.text) != char.jsonScale || Std.parseFloat(singInput.text) != char.singDuration
            || Std.parseFloat(posXInput.text) != char.characterOffset[0] || Std.parseFloat(posYInput.text) != char.characterOffset[1]
            || Std.parseFloat(camXInput.text) != char.cameraOffset[0] || Std.parseFloat(camYInput.text) != char.cameraOffset[1]
            || draftFlip != char.originalFlipX || draftAA != char.antialiasing;
    }

    function animationDraft():Bool {
        if (char == null) return false;
        var index = indexOfAnim(originalAnimName);
        if (index < 0)
            return animationInputText.text.trim() != "" || animationNameInputText.text.trim() != ""
                || animationIndicesInputText.text.trim() != "" || offsetXInput.text != "0"
                || offsetYInput.text != "0" || fpsInput.text != "24" || draftLoop;
        var a = char.animationsArray[index];
        return animationInputText.text.trim() != a.anim || animationNameInputText.text.trim() != a.name
            || animationIndicesInputText.text != a.indices.join(", ") || Std.parseFloat(fpsInput.text) != a.fps
            || Std.parseFloat(offsetXInput.text) != a.offsets[0] || Std.parseFloat(offsetYInput.text) != a.offsets[1]
            || draftLoop != a.loop;
    }

    function clearFocus():Void {
        for (f in allInputs) if (f != null) f.hasFocus = false;
    }

    function focused():Bool {
        for (f in allInputs) if (f != null && f.hasFocus) return true;
        return false;
    }

    function buildConfirmation():Void {
        confirmGroup = new FlxGroup();
        add(confirmGroup);
        var cover = hud(new FlxSprite().makeGraphic(FlxG.width, FlxG.height, 0xCC0B111B), confirmGroup);
        var w = 434;
        var x = Std.int((FlxG.width - w) / 2);
        var y = Std.int((FlxG.height - 148) / 2);
        box(x, y, w, 148, Theme.PANEL, confirmGroup);
        label(x + 16, y + 12, w - 32, "UNSAVED CHANGES", 20, Theme.EVENT, confirmGroup);
        confirmMessage = label(x + 16, y + 49, w - 32, "Discard edits?", 15, Theme.TEXT, confirmGroup);
        button(x + 16, y + 96, 193, 34, "Cancel", closeConfirm, confirmGroup);
        button(x + 225, y + 96, 193, 34, "Discard", function() {
            var cb = pendingAction;
            closeConfirm();
            if (cb != null) cb();
        }, confirmGroup, "danger");
        confirmGroup.visible = confirmGroup.active = false;
    }

    function askDiscard(text:String, callback:Void->Void):Void {
        if (char == null || (snapshot() == savedSnapshot && !propertiesDraft() && !animationDraft())) { callback(); return; }
        clearFocus();
        dragging = false;
        offsetHoldKey = -1;
        pendingAction = callback;
        confirmMessage.text = fit(text, confirmMessage.fieldWidth, 15);
        confirmGroup.visible = confirmGroup.active = true;
        // Prevent controls under the modal from receiving mouse input.
        for (item in members) if (item != null && item != confirmGroup) {
            if (Std.isOfType(item, FlxButton)) item.active = false;
        }
        charPanel.active = animPanel.active = false;
        searchText.active = false;
    }

    function closeConfirm():Void {
        pendingAction = null;
        confirmGroup.visible = confirmGroup.active = false;
        for (item in members) if (item != null && Std.isOfType(item, FlxButton)) item.active = true;
        charPanel.active = !inspectorMode;
        animPanel.active = inspectorMode;
        searchText.active = true;
    }

    function requestExit():Void {
        askDiscard("Leave without saving?", function() {
            leaving = true;
            clearFocus();
            FlxG.mouse.visible = false;
            system.StateTransition.switchTo(new states.editors.EditorMenuState());
            FlxG.sound.playMusic(TitleState.freakyMenu);
        });
    }

    function updateTitle():Void {
        if (char == null) return;
        appliedDirty = snapshot() != savedSnapshot;
        lastDraft = propertiesDraft() || animationDraft();
        refreshTitle();
    }

    function refreshTitle():Void {
        var text = characterToAdd + (appliedDirty || lastDraft ? " *" : "");
        titleText.text = fit(text, titleText.fieldWidth, 18);
    }

    function message(value:String, error:Bool = false):Void {
        if (statusText == null) return;
        statusText.color = error ? Theme.DANGER : Theme.ACCENT;
        statusText.text = fit(value, statusText.fieldWidth, 13);
        if (error) Logger.warn(value); else Logger.info(value);
    }

    var lastAtlasDrawError:String = null;

    function updatePreviewUI():Void {
        var error = char != null && char.adobeAtlas != null ? char.adobeAtlas.renderError : null;
        if (error != lastAtlasDrawError) {
            lastAtlasDrawError = error;
            if (error != null) message(error,true);
        }
        var name = "NO ANIMATION";
        var progress = 0.0;
        if (char != null && char.animation.curAnim != null) {
            var a = char.animation.curAnim;
            name = a.name + "  /  FRAME " + (a.curFrame + 1) + "/" + a.frames.length + "  /  " + a.frameRate + " FPS";
            progress = a.frames.length <= 1 ? 1 : a.curFrame / (a.frames.length - 1);
        }
        if (name != lastFrameLabel) {
            lastFrameLabel = name;
            frameText.text = fit(name, frameText.fieldWidth, 13);
            progressFill.scale.x = Math.max(0.01, (progressBack.width - 2) * progress);
        }
        var zoom = "ZOOM " + Math.round(camGame.zoom * 100) + "%" + (viewW >= 560 ? "  /  DRAG + WHEEL" : "");
        if (zoomText.text != zoom) zoomText.text = zoom;
        var offset = char != null && curAnim >= 0 && curAnim < char.animationsArray.length ?
            "OFFSET " + char.animationsArray[curAnim].offsets.join(", ") : "";
        if (offsetText.text != offset) offsetText.text = offset;
        var playback = previewPaused ? "Play" : "Pause";
        if (playButton.label.text != playback) playButton.label.text = playback;
        var repeat = viewW < 540 ? (previewRepeat ? "Loop" : "Once") : (previewRepeat ? "Repeat ON" : "Repeat OFF");
        if (repeatButton.label.text != repeat) repeatButton.label.text = repeat;
    }

    override function update(elapsed:Float):Void {
        var hadFocus = focused();
        var hadModal = confirmGroup != null && confirmGroup.visible;
        super.update(elapsed);
        if (!editorReady || leaving || _file != null || system.StateTransition.isBusy()) return;
        if (confirmGroup.visible) {
            if (FlxG.keys.justPressed.ESCAPE) closeConfirm();
            return;
        }
        if (hadModal) return;
        if (searchText.text != searchLast) {
            searchLast = searchText.text;
            firstRow = 0;
            rebuildFilter();
        }
        if (previewRepeat && !previewPaused && char != null && char.animation.curAnim != null && char.animation.curAnim.finished)
            playSelected(true);
        updatePreviewUI();
        var draft = propertiesDraft() || animationDraft();
        if (draft != lastDraft) { lastDraft = draft; refreshTitle(); }

        var mouse = FlxG.mouse.getScreenPosition(camHUD);
        var inView = mouse.x >= viewX && mouse.x < viewX + viewW && mouse.y >= viewY && mouse.y < viewY + viewH;
        var inList = mouse.x >= 10 && mouse.x < 10 + leftW && mouse.y >= panelY + 125 && mouse.y < bottomY;
        if (FlxG.mouse.wheel != 0) {
            if (inView) setZoom(camGame.zoom * Math.pow(1.12, FlxG.mouse.wheel));
            else if (inList) { firstRow -= FlxG.mouse.wheel; renderRows(); }
        }
        if (FlxG.mouse.justPressed && inList) {
            for (row in rows) if (row.index >= 0 && row.bg.visible && mouse.y >= row.bg.y && mouse.y < row.bg.y + row.bg.height) {
                if (browserMode) {
                    var id = charList[row.index];
                    if (id != characterToAdd || char == null)
                        askDiscard("Load " + fit(id, 260, 15) + "?", function() { loadChar(id); });
                } else selectAnimation(row.index, true);
                break;
            }
        }
        if (FlxG.mouse.justPressed && FlxG.mouse.overlaps(progressBack, camHUD))
            seekFrame((mouse.x - progressBack.x) / progressBack.width);
        if (FlxG.mouse.justPressed && inView) {
            dragging = true;
            dragX = mouse.x;
            dragY = mouse.y;
        }
        if (dragging) {
            if (!FlxG.mouse.pressed) dragging = false;
            else {
                camFollow.x -= (mouse.x - dragX) / camGame.zoom;
                camFollow.y -= (mouse.y - dragY) / camGame.zoom;
                dragX = mouse.x;
                dragY = mouse.y;
            }
        }
        mouse.put();

        if (hadFocus || focused()) {
            offsetHoldKey = -1;
            if (FlxG.keys.justPressed.ENTER || FlxG.keys.justPressed.ESCAPE) clearFocus();
            return;
        }
        if (FlxG.keys.justPressed.ESCAPE) { requestExit(); return; }
        if (FlxG.keys.pressed.CONTROL) {
            offsetHoldKey = -1;
            if (FlxG.keys.justPressed.Z) { if (FlxG.keys.pressed.SHIFT) redo(); else undo(); }
            else if (FlxG.keys.justPressed.Y) redo();
            else if (FlxG.keys.justPressed.S) saveCharacter("json");
            return;
        }
        if (char == null) return;
        var speed = 400 * elapsed / camGame.zoom * (FlxG.keys.pressed.SHIFT ? 3 : 1);
        if (FlxG.keys.pressed.I) camFollow.y -= speed;
        if (FlxG.keys.pressed.K) camFollow.y += speed;
        if (FlxG.keys.pressed.J) camFollow.x -= speed;
        if (FlxG.keys.pressed.L) camFollow.x += speed;
        if (FlxG.keys.pressed.Q) setZoom(camGame.zoom * Math.pow(0.45, elapsed));
        if (FlxG.keys.pressed.E) setZoom(camGame.zoom * Math.pow(2.2, elapsed));
        if (FlxG.keys.justPressed.R) fitCharacter();
        if (char.animationsArray.length > 0) {
            if (FlxG.keys.justPressed.W || FlxG.keys.justPressed.S) {
                var d = FlxG.keys.justPressed.W ? -1 : 1;
                selectAnimation((curAnim + d + char.animationsArray.length) % char.animationsArray.length);
            }
            if (FlxG.keys.justPressed.SPACE) { previewPaused = false; playSelected(true); }
            handleOffsetKeys(elapsed);
        }
    }

    function saveCharacter(format:String):Void {
        if (char == null || _file != null) return;
        clearFocus();
        if (propertiesDraft() || animationDraft()) {
            setInspector(animationDraft());
            message("Apply or reset draft changes before saving", true);
            return;
        }
        var data = currentData();
        if (format == "txt") {
            for (a in data.animations) {
                if (a.anim.indexOf(",") >= 0 || a.name.indexOf(",") >= 0 || a.anim.indexOf("=") >= 0 || a.name.indexOf("=") >= 0) {
                    message("TXT cannot store commas or = in anim names; save JSON", true);
                    return;
                }
            }
            if (data.spritePath.indexOf("=") >= 0 || data.healthIcon.indexOf("=") >= 0) {
                message("TXT cannot store = in asset names; save JSON", true);
                return;
            }
        }
        var content = format == "json" ? haxe.Json.stringify(data, null, "\t") : stringifyTxt(data);
        savingSnapshot = snapshot();
        _file = new FileReference();
        _file.addEventListener(Event.COMPLETE, onSaveComplete);
        _file.addEventListener(Event.CANCEL, onSaveCancel);
        _file.addEventListener(IOErrorEvent.IO_ERROR, onSaveError);
        try {
            _file.save(content, characterToAdd + "." + format);
        } catch (e:Dynamic) {
            cleanFile();
            message("Cannot save: " + Std.string(e), true);
        }
    }

    function cleanFile():Void {
        if (_file == null) return;
        _file.removeEventListener(Event.COMPLETE, onSaveComplete);
        _file.removeEventListener(Event.CANCEL, onSaveCancel);
        _file.removeEventListener(IOErrorEvent.IO_ERROR, onSaveError);
        _file = null;
    }

    function onSaveComplete(_:Event):Void {
        savedSnapshot = savingSnapshot;
        cleanFile();
        updateTitle();
        message("Character saved");
    }
    function onSaveCancel(_:Event):Void { cleanFile(); message("Save cancelled"); }
    function onSaveError(_:IOErrorEvent):Void { cleanFile(); message("Error saving character", true); }

    function stringifyTxt(data:CharJson):String {
        var lines = [
            "spritePath=" + data.spritePath,
            "healthIcon=" + data.healthIcon,
            "scale=" + data.scale,
            "flipX=" + data.flipX,
            "antialiasing=" + data.antialiasing,
            "singDuration=" + data.singDuration,
            "cameraOffset=" + data.cameraOffset.join(":"),
            "characterOffset=" + data.characterOffset.join(":")
        ];
        if (data.atlasType != null && data.atlasType != "") lines.push("atlasType=" + data.atlasType);
        if (data.atlasSize != null && data.atlasSize.length >= 2) lines.push("atlasSize=" + data.atlasSize.join(":"));
        for (a in data.animations) {
            normalizeAnim(a);
            lines.push("animation=" + [a.anim, a.name, Std.string(a.fps), Std.string(a.loop),
                a.offsets.join(":"), a.indices.join(" ")].join(","));
        }
        return lines.join("\n");
    }

    override public function destroy():Void {
        clearGhost();
        clearFocus();
        cleanFile();
        pendingAction = null;
        super.destroy();
    }
}
