package states.editors.week;

import flixel.FlxG;
import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.ui.FlxButton;
import flixel.group.FlxGroup;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.addons.ui.FlxInputText;
import flixel.addons.ui.FlxUIInputText;
import game.MenuCharacter.MenuChar;
import states.StoryMenuState.WeekData;
import states.editors.charting.ChartEditorTheme as Theme;
import openfl.net.FileReference;
import openfl.events.Event;
import openfl.events.IOErrorEvent;
import openfl.utils.Assets;
import flash.net.FileFilter;

using StringTools;

private typedef WeekEntry = {
    var fileName:String;
    var source:String;
    var data:WeekData;
}

private typedef WeekRow = {
    var bg:FlxSprite;
    var stripe:FlxSprite;
    var title:FlxText;
    var sub:FlxText;
    var index:Int;
}

/** Week workspace. Edits the engine's existing WeekData and MenuChar JSON formats. */
class WeekEditorState extends MusicBeatState {
    var weekFile:WeekData;
    var weekName:String = "week";
    var sourceName:String = "New week";
    var savedWeek:String = "";
    var installed:Array<WeekEntry> = [];
    var filtered:Array<Int> = [];
    var browserFirst:Int = 0;
    var selectedEntry:Int = -1;
    var selectedSong:Int = -1;
    var songFirst:Int = 0;
    var curTypeSelected:Int = 0;
    var previewDifficulty:Int = 0;
    var history:Array<String> = [];
    var future:Array<String> = [];
    var chartMatches:Array<String> = [];
    var portraits:Array<MenuChar> = [];
    var portraitBaseline:Array<String> = [];
    var portraitAvailable:Array<Bool> = [];
    var portraitSprites:Array<FlxSprite> = [];
    var portraitMissing:Array<FlxText> = [];
    var roleLabels:Array<FlxText> = [];
    var portraitGroup:FlxGroup;
    var previewBg:FlxSprite;
    var previewArt:FlxSprite;
    var previewArtMissing:FlxText;
    var previewArtKey:String = null;
    var previewTitle:FlxText;
    var diffLabel:FlxText;
    var previewRoles:Array<String> = ["OPPONENT", "PLAYER", "GF"];
    var previewFactor:Float = 1;
    // Preview-only references: installed offsets are not rewritten when centering.
    var portraitPreviewBaseX:Array<Int> = [0,0,0];
    var portraitPreviewBaseY:Array<Int> = [0,0,0];
    var portraitDisplayFactor:Array<Float> = [1,1,1];

    var camGame:FlxCamera;
    var camHUD:FlxCamera;
    var uiRoot:FlxGroup;
    var weekPanel:FlxGroup;
    var characterPanel:FlxGroup;
    var confirmGroup:FlxGroup;
    var confirmText:FlxText;
    var confirmAction:Void->Void;
    var portraitMode:Bool = false;
    var leaving:Bool = false;
    var editorReady:Bool = false;

    var leftW:Int;
    var rightW:Int;
    var rightX:Int;
    var centerX:Int;
    var centerW:Int;
    var viewY:Int;
    var viewH:Int;
    var tracksY:Int;
    var bottomY:Int;
    var panelY:Int = 62;

    var titleText:FlxText;
    var statusText:FlxText;
    var libraryRows:Array<WeekRow> = [];
    var trackRows:Array<WeekRow> = [];
    var searchText:FlxUIInputText;
    var previousSearch:String = "";
    var libraryCount:FlxText;
    var trackCount:FlxText;
    var songInput:FlxUIInputText;
    var weekTab:FlxButton;
    var charTab:FlxButton;
    var roleButtons:Array<FlxButton> = [];
    var inputs:Array<FlxInputText> = [];
    var input_weekName:FlxUIInputText;
    var input_texturePath:FlxUIInputText;
    var input_color:FlxUIInputText;
    var input_weekDifficulties:FlxUIInputText;
    var characterIds:Array<FlxUIInputText> = [];
    var colorSwatch:FlxSprite;
    var roleIdLabel:FlxText;
    var imageInputText:FlxUIInputText;
    var idleInputText:FlxUIInputText;
    var confirmInputText:FlxUIInputText;
    var scaleInput:FlxUIInputText;
    var offsetXInput:FlxUIInputText;
    var offsetYInput:FlxUIInputText;
    var holdKey:Int = -1;
    var holdAge:Float = 0;
    var repeatAge:Float = 0;
    var _file:FileReference;
    var fileMode:String = "";
    var saveSnapshot:String = "";
    var saveSlot:Int = -1;

    override public function create():Void {
        FlxG.mouse.visible = true;
        if (FlxG.sound.music != null) FlxG.sound.music.stop();

        leftW = Std.int(Math.max(208, Math.min(256, FlxG.width * 0.19)));
        rightW = Std.int(Math.max(322, Math.min(366, FlxG.width * 0.28)));
        rightX = FlxG.width - rightW - 10;
        centerX = leftW + 20;
        centerW = rightX - centerX - 10;
        bottomY = FlxG.height - 44;
        viewY = panelY + 45;
        viewH = Std.int(Math.min(310, (bottomY - panelY) * 0.40));
        tracksY = viewY + viewH + 72;

        // Like Character Editor, use a separate clipped preview, not a PlayState.
        camGame = new FlxCamera(centerX, viewY, centerW, viewH, 1);
        camGame.bgColor = Theme.BG;
        camHUD = new FlxCamera();
        camHUD.bgColor.alpha = 0;
        FlxG.cameras.reset(camGame);
        FlxG.cameras.add(camHUD);
        FlxCamera.defaultCameras = [camGame];
        previewFactor = Math.min(centerW / 1280.0, viewH / 386.0);
        buildPreview();
        uiRoot = new FlxGroup();
        add(uiRoot);
        buildUI();
        scanWeeks();
        if (installed.length > 0) openEntry(0); else openWeek(defaultWeek(), "week", "New week", -1, false);
        editorReady = true;
        super.create();
    }

    function hud<T:flixel.FlxBasic>(item:T, ?group:FlxGroup):T {
        item.cameras = [camHUD];
        (group == null ? uiRoot : group).add(item);
        return item;
    }

    function box(x:Float, y:Float, w:Int, h:Int, fill:Int = Theme.PANEL, ?group:FlxGroup):FlxSprite {
        return hud(Theme.box(x, y, Std.int(Math.max(1,w)), Std.int(Math.max(1,h)), fill), group);
    }

    function label(x:Float, y:Float, w:Float, value:String, size:Int = 14, color:Int = Theme.TEXT,
        ?group:FlxGroup, align:String = "left"):FlxText {
        var t = Theme.text(x, y, Math.max(1,w), value, size, color, align);
        t.wordWrap = false;
        return hud(t, group);
    }

    function button(x:Float, y:Float, w:Int, h:Int, title:String, cb:Void->Void,
        ?group:FlxGroup, kind:String = "normal", size:Int = 13):FlxButton {
        return hud(Theme.button(x,y,w,h,title,function() {
            if (leaving || _file != null || system.StateTransition.isBusy()) return;
            cb();
        },kind,size),group);
    }

    function input(x:Float, y:Float, w:Int, value:String, ?group:FlxGroup):FlxUIInputText {
        var f = Theme.input(x,y,w,value,15);
        #if desktop
        f.focusGained = function() FlxG.stage.window.textInputEnabled = true;
        #end
        inputs.push(f);
        return hud(f,group);
    }

    function field(x:Int,y:Int,w:Int,name:String,?group:FlxGroup):FlxUIInputText {
        label(x,y,w,name,12,Theme.MUTED,group);
        return input(x,y+20,w,"",group);
    }

    function fit(value:String,width:Float,size:Int):String {
        if (value == null) return "";
        value = value.replace("\n"," ").replace("\r","");
        var n = Std.int(Math.max(1,(width-5)/(size*0.66)));
        return value.length <= n ? value : n > 3 ? value.substr(0,n-3)+"..." : value.substr(0,n);
    }

    function makeRow(x:Int,y:Int,w:Int,h:Int):WeekRow {
        return {
            bg:hud(new FlxSprite(x,y).makeGraphic(w,h,FlxColor.WHITE)),
            stripe:hud(new FlxSprite(x,y).makeGraphic(3,h,Theme.ACCENT)),
            title:label(x+9,y+1,w-18,"",15),
            sub:label(x+9,y+(h<=32?17:19),w-18,"",11,Theme.MUTED),
            index:-1
        };
    }

    function buildPreview():Void {
        previewBg = new FlxSprite().makeGraphic(centerW,viewH,FlxColor.WHITE);
        previewBg.cameras = [camGame];
        add(previewBg);
        portraitGroup = new FlxGroup();
        portraitGroup.cameras = [camGame];
        add(portraitGroup);
        for (i in 0...3) {
            var sprite = new FlxSprite();
            sprite.visible = false;
            sprite.cameras = [camGame];
            portraitSprites.push(sprite);
            portraitGroup.add(sprite);
            var missing = Theme.text(centerW*i/3,viewH/2-9,centerW/3,"",12,0xFF131D2B,"center");
            missing.cameras = [camGame];
            missing.wordWrap = false;
            portraitMissing.push(missing);
            add(missing);
        }
    }

    function buildUI():Void {
        box(0,0,FlxG.width,panelY-6,Theme.BG);
        label(18,12,290,"WEEK EDITOR",29,Theme.ACCENT);
        titleText = label(286,18,FlxG.width-650,"",18);
        var sx = FlxG.width-348;
        button(sx,10,106,34,"Save Week",saveWeek,null,"primary");
        button(sx+114,10,110,34,"Import JSON",function() importFile("week"));
        button(sx+232,10,106,34,"ESC Back",requestExit);

        box(10,panelY,leftW,bottomY-panelY);
        label(21,panelY+10,leftW-22,"WEEK LIBRARY",18,Theme.ACCENT);
        searchText = input(21,panelY+43,leftW-22,"");
        label(21,panelY+69,leftW-22,"SEARCH WEEKS / MODS",11,Theme.MUTED);
        var rowTop = panelY+96;
        var count = Std.int(Math.max(1,(bottomY-rowTop-100)/44));
        for (i in 0...count) libraryRows.push(makeRow(18,rowTop+i*44,leftW-16,40));
        libraryCount = label(20,bottomY-93,leftW-20,"",12,Theme.MUTED,null,"center");
        var half = Std.int((leftW-26)/2);
        button(18,bottomY-67,half,29,"New",newWeek);
        button(24+half,bottomY-67,half,29,"Duplicate",duplicateWeek);
        button(18,bottomY-32,leftW-16,25,"Refresh Library",function() {scanWeeks(); message("Library refreshed");});

        box(centerX,panelY,centerW,40);
        previewTitle = label(centerX+10,panelY+9,centerW-188,"STORY PREVIEW",17,Theme.TEXT);
        button(centerX+centerW-162,panelY+5,28,30,"<",function() changeDifficulty(-1));
        diffLabel = label(centerX+centerW-130,panelY+11,96,"NORMAL",13,Theme.ACCENT,null,"center");
        button(centerX+centerW-30,panelY+5,26,30,">",function() changeDifficulty(1));

        // Role labels and texture sit below the clipped stage picture.
        var artY = viewY+viewH+4;
        box(centerX,artY,centerW,64);
        var roleW = Std.int(centerW/3);
        for (i in 0...3)
            roleLabels.push(label(centerX+i*roleW,artY+1,roleW,previewRoles[i],11,Theme.MUTED,null,"center"));
        previewArt = hud(new FlxSprite());
        previewArtMissing = label(centerX+8,artY+25,centerW-16,"",12,Theme.EVENT,null,"center");

        box(centerX,tracksY,centerW,bottomY-tracksY);
        label(centerX+10,tracksY+7,200,"TRACKLIST",17,Theme.ACCENT);
        trackCount = label(centerX+centerW-165,tracksY+10,155,"",12,Theme.MUTED,null,"right");
        var addW = 68;
        songInput = input(centerX+10,tracksY+32,centerW-20-addW*3-18,"");
        button(centerX+centerW-10-addW*3-12,tracksY+29,addW,28,"Add",addSong,null,"primary");
        button(centerX+centerW-10-addW*2-6,tracksY+29,addW,28,"Rename",renameSong);
        button(centerX+centerW-10-addW,tracksY+29,addW,28,"Reset",syncSongInput);
        var trackTop = tracksY+65;
        var tracks = Std.int(Math.max(1,(bottomY-trackTop-42)/35));
        for (i in 0...tracks) trackRows.push(makeRow(centerX+10,trackTop+i*35,centerW-20,32));
        var tw = Std.int((centerW-32)/3);
        button(centerX+8,bottomY-33,tw,27,"Move Up",function() moveSong(-1));
        button(centerX+12+tw,bottomY-33,tw,27,"Move Down",function() moveSong(1));
        button(centerX+16+tw*2,bottomY-33,tw,27,"Remove",removeSong,null,"danger");

        box(rightX,panelY,rightW,bottomY-panelY);
        var tabW = Std.int((rightW-26)/2);
        weekTab = button(rightX+8,panelY+10,tabW,30,"Week",function() setPortraitMode(false));
        charTab = button(rightX+14+tabW,panelY+10,tabW,30,"Menu Character",function() setPortraitMode(true));
        weekPanel = new FlxGroup();
        characterPanel = new FlxGroup();
        uiRoot.add(weekPanel);
        uiRoot.add(characterPanel);
        buildWeekPanel();
        buildPortraitPanel();
        setPortraitMode(false);

        box(0,bottomY+5,FlxG.width,FlxG.height-bottomY-5,Theme.BG);
        statusText = label(14,bottomY+13,FlxG.width*0.64,"Ready",13,Theme.ACCENT);
        label(FlxG.width*0.65,bottomY+13,FlxG.width*0.35-14,"CTRL+S Save   CTRL+Z Undo   ESC Back",12,Theme.MUTED,null,"right");

        buildConfirm();
    }

    function buildWeekPanel():Void {
        var x = rightX+14;
        var w = rightW-28;
        var y = panelY+53;
        label(x,y,w,"WEEK PROPERTIES",17,Theme.ACCENT,weekPanel);
        input_weekName = field(x,y+30,w,"DISPLAY NAME",weekPanel);
        input_texturePath = field(x,y+82,w,"WEEK TEXTURE (storymenu/)",weekPanel);
        input_color = field(x,y+134,w-42,"BACKGROUND COLOR (#RRGGBB)",weekPanel);
        colorSwatch = hud(new FlxSprite(x+w-34,y+156).makeGraphic(32,23,FlxColor.WHITE),weekPanel);
        var presets = ["#F9CF51","#59DEC9","#C19CF9","#F191A0"];
        var sw = Std.int((w-18)/4);
        for (i in 0...presets.length) {
            var c = presets[i];
            var swatch = button(x+i*(sw+6),y+181,sw,22,c,function() {
                input_color.text = c;
                colorSwatch.color = parseColor(c);
            },weekPanel,"normal",10);
            swatch.label.color = parseColor(c);
        }
        for (i in 0...3)
            characterIds.push(field(x,y+215+i*48,w,previewRoles[i]+" MENU CHARACTER ID",weekPanel));
        input_weekDifficulties = field(x,y+359,w,"DIFFICULTIES (COMMA SEPARATED)",weekPanel);
        button(x,y+412,w,32,"Apply Week Properties",applyWeekProperties,weekPanel,"primary");
        var half = Std.int((w-8)/2);
        button(x,y+454,half,30,"Check Charts",validateWeek,weekPanel);
        button(x+half+8,y+454,half,30,"Reset Form",function() syncWeekForm(),weekPanel);
        button(x,y+492,half,28,"Undo",undo,weekPanel);
        button(x+half+8,y+492,half,28,"Redo",redo,weekPanel);
    }

    function buildPortraitPanel():Void {
        var x = rightX+14;
        var w = rightW-28;
        var y = panelY+53;
        label(x,y,w,"MENU CHARACTER",17,Theme.ACCENT,characterPanel);
        var third = Std.int((w-10)/3);
        for (i in 0...3) {
            var slot = i;
            roleButtons.push(button(x+i*(third+5),y+30,third,28,previewRoles[i],function() selectRole(slot),characterPanel));
        }
        roleIdLabel = label(x,y+67,w,"",14,Theme.MUTED,characterPanel);
        imageInputText = field(x,y+95,w,"SPRITE PATH (week-characters/)",characterPanel);
        idleInputText = field(x,y+147,w,"IDLE ANIMATION PREFIX",characterPanel);
        confirmInputText = field(x,y+199,w,"CONFIRM ANIMATION PREFIX",characterPanel);
        scaleInput = field(x,y+251,w,"SCALE",characterPanel);
        var half = Std.int((w-8)/2);
        offsetXInput = field(x,y+303,half,"OFFSET X",characterPanel);
        offsetYInput = field(x+half+8,y+303,half,"OFFSET Y",characterPanel);
        button(x,y+356,w,32,"Apply Portrait",applyPortrait,characterPanel,"primary");
        button(x,y+397,half,28,"Play Idle",function() playPortrait("idle"),characterPanel);
        button(x+half+8,y+397,half,28,"Play Confirm",function() playPortrait("confirm"),characterPanel);
        button(x,y+434,half,30,"Import Portrait",function() importFile("portrait"),characterPanel);
        button(x+half+8,y+434,half,30,"Save Portrait",saveCharacter,characterPanel,"primary");
        button(x,y+472,half,27,"Reset Form",syncPortraitForm,characterPanel);
        button(x+half+8,y+472,half,27,"Revert File",revertPortrait,characterPanel,"danger");
        label(x,y+503,w,"Arrows: offset / Shift: 10px",12,Theme.MUTED,characterPanel);
        label(x,y+524,w,"Portrait JSON saves separately.",12,Theme.MUTED,characterPanel);
    }

    function setPortraitMode(value:Bool):Void {
        clearFocus();
        portraitMode = value;
        weekPanel.visible = weekPanel.active = !value;
        characterPanel.visible = characterPanel.active = value;
        weekTab.label.color = value ? Theme.TEXT : Theme.ACCENT;
        charTab.label.color = value ? Theme.ACCENT : Theme.TEXT;
        refreshRoleHighlight();
    }

    function defaultWeek():WeekData {
        return {name:"New Week",texture:"week1",songs:["Bopeebo"],characters:["dad","bf","gf"],
            difficulties:["easy","normal","hard"],color:"#F9CF51"};
    }

    function defaultPortrait(id:String):MenuChar {
        return {spritePath:id == "" ? "dad" : id,scale:1,offsets:[0,0],idle:"idle",confirm:"idle"};
    }

    function str(value:Dynamic, fallback:String = ""):String {
        return Std.isOfType(value,String) ? cast value : fallback;
    }

    function stringArray(value:Dynamic, keepEmpty:Bool = false):Array<String> {
        var result:Array<String> = [];
        if (Std.isOfType(value, Array)) {
            var list:Array<Dynamic> = cast value;
            for (item in list) if (Std.isOfType(item,String)) {
                var text:String = cast item;
                text = text.trim();
                if (keepEmpty || text != "") result.push(text);
            }
        }
        return result;
    }

    function normalizeWeek(raw:Dynamic):WeekData {
        if (raw == null || !Std.isOfType(Reflect.field(raw,"songs"),Array)
            || !Std.isOfType(Reflect.field(raw,"characters"),Array)) throw "Not a week JSON";
        var chars = stringArray(Reflect.field(raw,"characters"),true);
        while (chars.length < 3) chars.push("");
        var diffs = stringArray(Reflect.field(raw,"difficulties"));
        if (diffs.length == 0) diffs = ["easy","normal","hard"];
        return {
            name:str(Reflect.field(raw,"name"),"Untitled Week"),
            texture:str(Reflect.field(raw,"texture"),"week1"),
            songs:stringArray(Reflect.field(raw,"songs")),
            characters:chars.slice(0,3),
            difficulties:[for (d in diffs) d.toLowerCase()],
            color:str(Reflect.field(raw,"color"),"#F9CF51")
        };
    }

    function normalizePortrait(raw:Dynamic):MenuChar {
        if (raw == null || !Std.isOfType(Reflect.field(raw,"spritePath"),String)) throw "Not a menu character JSON";
        var rawScale = Std.parseFloat(Std.string(Reflect.field(raw,"scale")));
        if (Math.isNaN(rawScale) || rawScale <= 0 || rawScale > 30) rawScale = 1;
        var off:Array<Int> = [0,0];
        var value:Dynamic = Reflect.field(raw,"offsets");
        if (Std.isOfType(value,Array)) {
            var arr:Array<Dynamic> = cast value;
            for (i in 0...2) if (i < arr.length) {
                var parsed = Std.parseFloat(Std.string(arr[i]));
                if (!Math.isNaN(parsed) && Math.abs(parsed) <= 50000) off[i] = Std.int(parsed);
            }
        }
        var idle = str(Reflect.field(raw,"idle"),"idle");
        var confirm = str(Reflect.field(raw,"confirm"),idle);
        return {spritePath:str(Reflect.field(raw,"spritePath")),scale:rawScale,offsets:off,idle:idle,
            confirm:confirm == "" ? idle : confirm};
    }

    function weekSnapshot():String {return weekFile == null ? "" : haxe.Json.stringify(weekFile);}
    function portraitSnapshot(i:Int):String {return haxe.Json.stringify(portraits[i]);}
    function copyWeek(data:WeekData):WeekData {return cast haxe.Json.parse(haxe.Json.stringify(data));}

    function scanWeeks():Void {
        installed = [];
        try {
            var root:Dynamic = haxe.Json.parse(Assets.getText(Paths.json("weeks/weeks")));
            if (Std.isOfType(Reflect.field(root,"weeks"),Array)) {
                var entries:Array<Dynamic> = cast Reflect.field(root,"weeks");
                for (i in 0...entries.length) addInstalled(entries[i],"week"+(i+1),"BASE GAME");
            }
        } catch (e:Dynamic) {Logger.log("Week Editor: base list unavailable: "+e);}
        #if sys
        for (mod in ModPaths.getModFolders()) if (mod.enabled) {
            var folder = ModPaths.modPath(mod.folder,"data/weeks");
            if (!ModPaths.isDirectory(folder)) continue;
            for (name in ModPaths.readDirectory(folder)) if (name.toLowerCase().endsWith(".json")) {
                var path = ModPaths.modPath(mod.folder,"data/weeks/"+name);
                if (ModPaths.isDirectory(path)) continue;
                try {
                    var raw:Dynamic = haxe.Json.parse(ModPaths.readContent(path));
                    if (Reflect.field(raw,"weeks") == null)
                        addInstalled(raw,name.substr(0,name.length-5),mod.folder);
                } catch (e:Dynamic) {Logger.log("Week Editor: invalid week "+name+": "+e);}
            }
        }
        #end
        selectedEntry = -1;
        if (weekFile != null)
            for (i in 0...installed.length)
                if (installed[i].source == sourceName && installed[i].fileName == weekName) {selectedEntry=i; break;}
        filterLibrary();
    }

    function addInstalled(raw:Dynamic,name:String,source:String):Void {
        try {
            var data = normalizeWeek(raw);
            installed.push({fileName:name,source:source,data:data});
        } catch (e:Dynamic) {Logger.log("Week Editor: skipped "+source+"/"+name+": "+e);}
    }

    function filterLibrary():Void {
        filtered = [];
        var q = searchText.text.toLowerCase().trim();
        for (i in 0...installed.length) {
            var entry = installed[i];
            if ((entry.data.name+" "+entry.fileName+" "+entry.source).toLowerCase().indexOf(q) >= 0) filtered.push(i);
        }
        renderLibrary();
    }

    function setRow(row:WeekRow,index:Int,title:String,sub:String,selected:Bool):Void {
        row.index = index;
        var visible = index >= 0;
        row.bg.visible = row.title.visible = row.sub.visible = visible;
        row.stripe.visible = visible && selected;
        if (!visible) return;
        row.bg.color = selected ? 0xFF24464F : Theme.SURFACE;
        row.title.color = selected ? Theme.ACCENT : Theme.TEXT;
        row.title.text = fit(title,row.title.fieldWidth,15);
        row.sub.text = fit(sub,row.sub.fieldWidth,11);
    }

    function renderLibrary():Void {
        browserFirst = Std.int(Math.max(0,Math.min(browserFirst,filtered.length-libraryRows.length)));
        for (i in 0...libraryRows.length) {
            if (browserFirst+i >= filtered.length) {setRow(libraryRows[i],-1,"","",false); continue;}
            var index = filtered[browserFirst+i];
            var entry = installed[index];
            setRow(libraryRows[i],index,entry.data.name,entry.source+" / "+entry.data.songs.length+" tracks",index==selectedEntry);
        }
        libraryCount.text = filtered.length == 0 ? "No weeks found" :
            (browserFirst+1)+"-"+Std.int(Math.min(filtered.length,browserFirst+libraryRows.length))+" / "+filtered.length;
    }

    function openEntry(index:Int):Void {
        if (index < 0 || index >= installed.length) return;
        var entry = installed[index];
        openWeek(entry.data,entry.fileName,entry.source,index,true);
    }

    function openWeek(data:WeekData,file:String,source:String,index:Int,saved:Bool):Void {
        clearFocus();
        weekFile = copyWeek(data);
        Logger.info("Week editor: " + file + " from " + source + " | tracks=" + weekFile.songs.length);
        weekName = file;
        sourceName = source;
        selectedEntry = index;
        savedWeek = saved ? weekSnapshot() : "";
        history = [];
        future = [];
        selectedSong = weekFile.songs.length > 0 ? 0 : -1;
        songFirst = 0;
        previewDifficulty = 0;
        chartMatches = [];
        portraits = [];
        portraitBaseline = [];
        portraitAvailable = [];
        for (i in 0...3) {
            portraits.push(defaultPortrait(weekFile.characters[i]));
            portraitBaseline.push("");
            portraitAvailable.push(false);
            loadPortraitForRole(i);
        }
        curTypeSelected = 0;
        syncWeekForm();
        syncPortraitForm();
        syncSongInput();
        previewArtKey=null;
        refreshPreview();
        renderLibrary();
        renderTracks();
        setPortraitMode(false);
        message("Loaded "+weekFile.name);
    }

    function newWeek():Void {
        askDiscard("Create a new week?",function() openWeek(defaultWeek(),"week","New week",-1,false));
    }

    function duplicateWeek():Void {
        if (weekFile == null || weekDraft() || songDraft()) {message("Apply or reset the current form first",true); return;}
        var copy = copyWeek(weekFile);
        copy.name += " Copy";
        if (anyPortraitDirty() || portraitDraft())
            askDiscard("Duplicate week and discard unsaved portraits?",function() openWeek(copy,weekName+"-copy","New copy",-1,false));
        else openWeek(copy,weekName+"-copy","New copy",-1,false);
    }

    function parseColor(value:String):Int {
        if (value == null || value.trim() == "") return 0xFFF9CF51;
        var parsed = FlxColor.fromString(value.trim());
        if (parsed == null) return 0xFFF9CF51;
        return parsed;
    }

    function syncWeekForm():Void {
        if (weekFile == null) return;
        input_weekName.text = weekFile.name;
        input_texturePath.text = weekFile.texture;
        input_color.text = weekFile.color == null ? "" : weekFile.color;
        input_weekDifficulties.text = weekFile.difficulties.join(", ");
        for (i in 0...3) characterIds[i].text = weekFile.characters[i];
        colorSwatch.color = parseColor(weekFile.color);
    }

    function weekDraft():Bool {
        if (weekFile == null) return false;
        if (input_weekName.text.trim() != weekFile.name || input_texturePath.text.trim() != weekFile.texture
            || input_color.text.trim() != (weekFile.color == null ? "" : weekFile.color)
            || input_weekDifficulties.text != weekFile.difficulties.join(", ")) return true;
        for (i in 0...3) if (characterIds[i].text.trim() != weekFile.characters[i]) return true;
        return false;
    }

    function safeId(value:String, allowFolders:Bool = false):Bool {
        if (value == null || value == "" || value.indexOf("..") >= 0 || value.indexOf("\\") >= 0
            || value.indexOf(":") >= 0 || value.indexOf("\n") >= 0 || value.indexOf("\r") >= 0) return false;
        if (!allowFolders && value.indexOf("/") >= 0) return false;
        return !value.startsWith("/") && !value.endsWith("/");
    }

    function applyWeekProperties():Void {
        if (weekFile == null) return;
        if (songDraft()) {message("Add, rename or reset the typed song first",true);return;}
        try {
            var next = copyWeek(weekFile);
            next.name = input_weekName.text.trim();
            next.texture = input_texturePath.text.trim();
            next.color = input_color.text.trim();
            if (next.name == "" || !safeId(next.texture,true)) throw "Invalid week name or texture path";
            if (next.color != "" && FlxColor.fromString(next.color) == null) throw "Invalid color (use #RRGGBB)";
            next.difficulties = [];
            for (part in input_weekDifficulties.text.split(",")) {
                var d = part.trim().toLowerCase();
                if (d == "") continue;
                if (!safeId(d)) throw "Invalid difficulty: "+d;
                if (next.difficulties.indexOf(d) < 0) next.difficulties.push(d);
            }
            if (next.difficulties.length == 0) throw "Add at least one difficulty";
            if (next.difficulties.length > 32) throw "Maximum 32 difficulties";
            next.characters = [for (f in characterIds) f.text.trim()];
            for (i in 0...3) {
                if (next.characters[i] != "" && !safeId(next.characters[i],true)) throw "Invalid character ID";
                if (next.characters[i] != weekFile.characters[i] &&
                    (portraitDirty(i) || (i==curTypeSelected && portraitDraft())))
                    throw "Save or reset the edited portrait before changing its ID";
            }
            if (haxe.Json.stringify(next) != weekSnapshot()) {
                recordUndo();
                applyWeekModel(next);
            } else syncWeekForm();
            message("Week properties applied");
        } catch (e:Dynamic) {message(Std.string(e),true);}
    }

    function applyWeekModel(next:WeekData):Void {
        var old = weekFile;
        var keepPortraitDraft = portraitDraft() && old.characters[curTypeSelected] == next.characters[curTypeSelected];
        weekFile = next;
        for (i in 0...3) if (old.characters[i] != next.characters[i]) {
            loadPortraitForRole(i);
            renderPortrait(i);
        }
        previewDifficulty = Std.int(Math.max(0,Math.min(previewDifficulty,weekFile.difficulties.length-1)));
        selectedSong = weekFile.songs.length == 0 ? -1 : Std.int(Math.max(0,Math.min(selectedSong,weekFile.songs.length-1)));
        chartMatches = [];
        syncWeekForm();
        if (!keepPortraitDraft) syncPortraitForm();
        syncSongInput();
        refreshPreview(false);
        renderTracks();
    }

    function recordUndo():Void {
        history.push(weekSnapshot());
        if (history.length > 64) history.shift();
        future = [];
    }

    function undo():Void {
        if (history.length == 0) return;
        if (weekDraft() || songDraft() || portraitDraft() || anyPortraitDirty()) {
            message("Apply/reset form and save portraits before undo",true); return;
        }
        future.push(weekSnapshot());
        var next:WeekData = cast haxe.Json.parse(history.pop());
        applyWeekModel(next);
        message("Week undo");
    }

    function redo():Void {
        if (future.length == 0) return;
        if (weekDraft() || songDraft() || portraitDraft() || anyPortraitDirty()) {
            message("Apply/reset form and save portraits before redo",true); return;
        }
        history.push(weekSnapshot());
        var next:WeekData = cast haxe.Json.parse(future.pop());
        applyWeekModel(next);
        message("Week redo");
    }

    function renderTracks():Void {
        if (weekFile == null) return;
        songFirst = Std.int(Math.max(0,Math.min(songFirst,weekFile.songs.length-trackRows.length)));
        for (i in 0...trackRows.length) {
            var n = songFirst+i;
            if (n >= weekFile.songs.length) {setRow(trackRows[i],-1,"","",false); continue;}
            var check = chartMatches.length == weekFile.songs.length ? chartMatches[n] : "";
            setRow(trackRows[i],n,StringTools.lpad(Std.string(n+1),"0",2)+"  "+weekFile.songs[n],
                check == "" ? "Track "+(n+1) : check,n==selectedSong);
        }
        trackCount.text = weekFile.songs.length+" TRACKS";
    }

    function scrollSelectedSong():Void {
        if (selectedSong < songFirst) songFirst = selectedSong;
        if (selectedSong >= songFirst+trackRows.length) songFirst = selectedSong-trackRows.length+1;
        renderTracks();
    }

    function syncSongInput():Void {
        songInput.text = selectedSong >= 0 && selectedSong < weekFile.songs.length ? weekFile.songs[selectedSong] : "";
    }

    function songDraft():Bool {
        if (weekFile == null) return false;
        return songInput.text.trim() != (selectedSong >= 0 && selectedSong < weekFile.songs.length ? weekFile.songs[selectedSong] : "");
    }

    function selectSong(index:Int):Void {
        if (songDraft()) {message("Add, rename or reset the typed song first",true); return;}
        selectedSong=index;
        syncSongInput();
        scrollSelectedSong();
    }

    function addSong():Void {
        var song = songInput.text.trim();
        if (!safeId(song)) {message("Enter a valid song folder/name",true); return;}
        recordUndo();
        weekFile.songs.push(song);
        selectedSong=weekFile.songs.length-1;
        chartMatches=[];
        syncSongInput();
        scrollSelectedSong();
        message("Added "+song);
    }

    function renameSong():Void {
        if (selectedSong < 0 || selectedSong >= weekFile.songs.length) return;
        var song = songInput.text.trim();
        if (!safeId(song)) {message("Enter a valid song name",true); return;}
        if (weekFile.songs[selectedSong] != song) {
            recordUndo();
            weekFile.songs[selectedSong]=song;
            chartMatches=[];
        }
        syncSongInput();
        renderTracks();
        message("Track updated");
    }

    function removeSong():Void {
        if (selectedSong < 0 || selectedSong >= weekFile.songs.length) return;
        if (songDraft()) {message("Apply or reset the typed song first",true); return;}
        recordUndo();
        weekFile.songs.splice(selectedSong,1);
        selectedSong=Std.int(Math.min(selectedSong,weekFile.songs.length-1));
        chartMatches=[];
        syncSongInput();
        scrollSelectedSong();
        message("Track removed (Ctrl+Z to undo)");
    }

    function moveSong(delta:Int):Void {
        if (songDraft()) {message("Apply or reset the typed song first",true); return;}
        var next=selectedSong+delta;
        if (selectedSong < 0 || next < 0 || next >= weekFile.songs.length) return;
        recordUndo();
        var value=weekFile.songs[selectedSong];
        weekFile.songs[selectedSong]=weekFile.songs[next];
        weekFile.songs[next]=value;
        selectedSong=next;
        chartMatches=[];
        syncSongInput();
        scrollSelectedSong();
    }

    function assetExists(relative:String):Bool {
        #if sys
        if (ModPaths.exists(ModPaths.modFolder(relative))) return true;
        #end
        var path = Paths.file(relative,relative.endsWith(".png") ? IMAGE : TEXT);
        if (Assets.exists(path)) return true;
        #if sys
        if (sys.FileSystem.exists(path)) return true;
        #end
        return false;
    }

    function loadPortraitForRole(i:Int):Void {
        var id = weekFile.characters[i];
        var data = defaultPortrait(id);
        var available = false;
        if (id != "" && safeId(id,true)) {
            try {
                var raw:String = null;
                #if sys
                var path = ModPaths.data("weeks/characters/"+id);
                if (ModPaths.exists(path)) raw=ModPaths.readContent(path);
                #end
                if (raw == null) {
                    var path = Paths.json("weeks/characters/"+id);
                    if (Assets.exists(path)) raw=Assets.getText(path);
                    #if sys
                    else if (sys.FileSystem.exists(path)) raw=sys.io.File.getContent(path);
                    #end
                }
                if (raw != null) {data=normalizePortrait(haxe.Json.parse(raw)); available=true;}
            } catch (e:Dynamic) {Logger.log("Week Editor portrait "+id+": "+e);}
        }
        portraits[i]=data;
        portraitAvailable[i]=available;
        portraitBaseline[i]=portraitSnapshot(i);
        setPortraitPreviewBase(i,data);
    }

    function syncPortraitForm():Void {
        if (weekFile == null || portraits.length < 3) return;
        var data=portraits[curTypeSelected];
        var id=weekFile.characters[curTypeSelected];
        roleIdLabel.text=fit(id == "" ? "EMPTY SLOT - set ID in Week" : "ID: "+id,roleIdLabel.fieldWidth,14);
        imageInputText.text=data.spritePath;
        idleInputText.text=data.idle;
        confirmInputText.text=data.confirm;
        scaleInput.text=Std.string(data.scale);
        offsetXInput.text=Std.string(data.offsets[0]);
        offsetYInput.text=Std.string(data.offsets[1]);
        refreshRoleHighlight();
    }

    function selectRole(i:Int):Void {
        if (i == curTypeSelected) return;
        if (portraitDraft()) {message("Apply or reset portrait form first",true); return;}
        curTypeSelected=i;
        syncPortraitForm();
    }

    function portraitDraft():Bool {
        if (portraits.length < 3) return false;
        var p=portraits[curTypeSelected];
        return imageInputText.text.trim()!=p.spritePath || idleInputText.text.trim()!=p.idle
            || confirmInputText.text.trim()!=p.confirm || Std.parseFloat(scaleInput.text)!=p.scale
            || Std.parseFloat(offsetXInput.text)!=p.offsets[0] || Std.parseFloat(offsetYInput.text)!=p.offsets[1];
    }

    function portraitDirty(i:Int):Bool {
        return portraits.length > i && portraitBaseline.length > i && portraitSnapshot(i)!=portraitBaseline[i];
    }

    function anyPortraitDirty():Bool {
        for (i in 0...3) if (portraitDirty(i)) return true;
        return false;
    }

    function numberFrom(f:FlxInputText,min:Float,max:Float,integer:Bool=false):Float {
        var raw=f.text.trim();
        var pattern=~/^-?[0-9]+(\.[0-9]+)?$/;
        var value=Std.parseFloat(raw);
        if (!pattern.match(raw) || Math.isNaN(value) || value<min || value>max || (integer && value!=Math.floor(value)))
            throw "Invalid value: "+raw;
        return value;
    }

    function getPortraitAtlas(data:MenuChar):FlxAtlasFrames {
        if (!safeId(data.spritePath,true)) throw "Invalid sprite path";
        // MenuCharacter itself uses Sparrow XML, so preview the same format.
        var atlas=Paths.getSparrowAtlas("week-characters/"+data.spritePath);
        if (atlas == null || atlas.frames.length==0) throw "Missing portrait atlas: "+data.spritePath;
        return atlas;
    }

    function prefixExists(atlas:FlxAtlasFrames,prefix:String):Bool {
        if (prefix == null || prefix == "") return false;
        for (frame in atlas.frames) if (frame.name != null && frame.name.startsWith(prefix)) return true;
        return false;
    }

    function applyPortrait():Void {
        if (weekFile.characters[curTypeSelected]=="") {message("Set a character ID in Week first",true); return;}
        try {
            var next:MenuChar={
                spritePath:imageInputText.text.trim(),
                idle:idleInputText.text.trim(),
                confirm:confirmInputText.text.trim(),
                scale:numberFrom(scaleInput,0.01,30),
                offsets:[Std.int(numberFrom(offsetXInput,-50000,50000,true)),Std.int(numberFrom(offsetYInput,-50000,50000,true))]
            };
            var atlas=getPortraitAtlas(next);
            if (!prefixExists(atlas,next.idle)) throw "Idle prefix has no atlas frames";
            if (next.confirm=="") next.confirm=next.idle;
            if (!prefixExists(atlas,next.confirm)) throw "Confirm prefix has no atlas frames";
            if (!portraitAvailable[curTypeSelected]) portraitBaseline[curTypeSelected]="";
            if (!portraitAvailable[curTypeSelected] || next.spritePath!=portraits[curTypeSelected].spritePath)
                setPortraitPreviewBase(curTypeSelected,next);
            portraits[curTypeSelected]=next;
            portraitAvailable[curTypeSelected]=true;
            installPortrait(curTypeSelected,atlas);
            syncPortraitForm();
            message("Portrait applied - save portrait JSON separately");
        } catch (e:Dynamic) {message(Std.string(e),true);}
    }

    function setPortraitPreviewBase(i:Int,data:MenuChar):Void {
        portraitPreviewBaseX[i]=data.offsets[0];
        portraitPreviewBaseY[i]=data.offsets[1];
    }

    function updatePortraitPreviewOffset(i:Int):Void {
        var data=portraits[i];
        var sprite=portraitSprites[i];
        var factor=portraitDisplayFactor[i];
        // Center the pose loaded from disk, while keeping edited offsets
        // visible relative to that pose. Export still uses data.offsets.
        sprite.offset.set((data.offsets[0]-portraitPreviewBaseX[i])*factor,
            (data.offsets[1]-portraitPreviewBaseY[i])*factor);
    }

    function installPortrait(i:Int,atlas:FlxAtlasFrames):Void {
        var sprite=portraitSprites[i];
        var data=portraits[i];
        if (sprite.animation.getByName("idle")!=null) sprite.animation.remove("idle");
        if (sprite.animation.getByName("confirm")!=null) sprite.animation.remove("confirm");
        sprite.frames=atlas;
        sprite.antialiasing=true;
        if (!prefixExists(atlas,data.idle)) throw "Missing idle prefix";
        sprite.animation.addByPrefix("idle",data.idle,24,true);
        if (prefixExists(atlas,data.confirm)) sprite.animation.addByPrefix("confirm",data.confirm,24,false);
        sprite.animation.play("idle",true);
        // Fit the visible envelope of idle and confirm, including atlas trim
        // offsets, rather than centering the whole untrimmed source canvas.
        // Keep the envelope fixed during playback to avoid pose-size jitter.
        var minX:Float=sprite.frame.offset.x;
        var minY:Float=sprite.frame.offset.y;
        var maxX:Float=minX+sprite.frame.frame.width;
        var maxY:Float=minY+sprite.frame.frame.height;
        for (frame in atlas.frames) {
            if (frame.name==null || (!frame.name.startsWith(data.idle)
                && (data.confirm=="" || !frame.name.startsWith(data.confirm)))) continue;
            var right=frame.offset.x+frame.frame.width;
            var bottom=frame.offset.y+frame.frame.height;
            // Fall back to the full source envelope for atypical atlas frames.
            if (right>frame.sourceSize.x || bottom>frame.sourceSize.y) {
                minX=Math.min(minX,0);
                minY=Math.min(minY,0);
                maxX=Math.max(maxX,frame.sourceSize.x);
                maxY=Math.max(maxY,frame.sourceSize.y);
            } else {
                minX=Math.min(minX,frame.offset.x);
                minY=Math.min(minY,frame.offset.y);
                maxX=Math.max(maxX,right);
                maxY=Math.max(maxY,bottom);
            }
        }
        var frameW:Float=Math.max(1,maxX-minX);
        var frameH:Float=Math.max(1,maxY-minY);
        var slotW=centerW/3.0;
        var factor=Math.min(previewFactor,Math.min(
            Math.max(1,slotW-22)/(frameW*data.scale),
            Math.max(1,viewH-28)/(frameH*data.scale)));
        portraitDisplayFactor[i]=factor;
        var scale=data.scale*factor;
        sprite.scale.set(scale,scale);
        sprite.updateHitbox();
        // Use the top-left origin so Flixel's scaling pivot cannot shift the
        // visible sprite down/right when its frame is larger than the preview.
        sprite.origin.set(0,0);
        sprite.setPosition(slotW*(i+0.5)-(minX+maxX)*scale/2,
            viewH*0.52-(minY+maxY)*scale/2);
        updatePortraitPreviewOffset(i);
        sprite.visible=true;
        portraitMissing[i].visible=false;
    }

    function renderPortrait(i:Int):Void {
        var id=weekFile.characters[i];
        portraitSprites[i].visible=false;
        portraitMissing[i].visible=false;
        if (id=="") {
            portraitMissing[i].text="EMPTY";
            portraitMissing[i].visible=true;
            return;
        }
        if (portraitAvailable[i]) {
            try {installPortrait(i,getPortraitAtlas(portraits[i])); return;}
            catch (e:Dynamic) {Logger.log("Week Editor preview "+id+": "+e);}
        }
        portraitMissing[i].text=fit("Missing: "+id,portraitMissing[i].fieldWidth,12);
        portraitMissing[i].visible=true;
    }

    function refreshRoleHighlight():Void {
        if (roleButtons.length<3 || weekFile==null) return;
        for (i in 0...3) {
            roleButtons[i].label.color=i==curTypeSelected ? Theme.ACCENT : Theme.TEXT;
            portraitSprites[i].alpha=portraitMode && i!=curTypeSelected ? 0.38 : 1;
            var id=weekFile.characters[i];
            roleLabels[i].text=fit(previewRoles[i]+" / "+(id==""?"EMPTY":id)+(portraitDirty(i)?" *":""),
                roleLabels[i].fieldWidth,11);
            roleLabels[i].color=portraitMode && i==curTypeSelected ? Theme.ACCENT : Theme.MUTED;
        }
    }

    function revertPortrait():Void {
        var i=curTypeSelected;
        var action=function() {
            loadPortraitForRole(i);
            renderPortrait(i);
            syncPortraitForm();
            refreshRoleHighlight();
            message("Restored installed portrait");
        };
        if (portraitDraft() || portraitDirty(i)) askConfirmation("Revert portrait to installed JSON?",action);
        else action();
    }

    function playPortrait(name:String):Void {
        if (portraitDraft()) {message("Apply the portrait form first",true); return;}
        var s=portraitSprites[curTypeSelected];
        if (s.visible && s.animation.getByName(name)!=null) s.animation.play(name,true);
        else message("Animation not available",true);
    }

    function refreshPreview(reloadPortraits:Bool=true):Void {
        previewBg.color=parseColor(weekFile.color);
        // Keep missing-asset labels legible on dark custom backgrounds.
        var color:Int=previewBg.color;
        var bright=((color>>16)&255)*0.299+((color>>8)&255)*0.587+(color&255)*0.114;
        for (i in 0...3) {
            portraitMissing[i].color=bright>130 ? Theme.BG : Theme.TEXT;
            if (reloadPortraits) renderPortrait(i);
        }
        previewTitle.text=fit(weekFile.name,previewTitle.fieldWidth,17);
        var key="storymenu/"+weekFile.texture;
        if (previewArtKey != key) {
            previewArtKey=key;
            previewArt.visible=false;
            previewArtMissing.visible=true;
            try {
                if (!safeId(weekFile.texture,true) || !assetExists("images/"+key+".png")) throw "missing";
                previewArt.loadGraphic(Paths.image(key));
                var ratio=Math.min((centerW-30)/previewArt.frameWidth,42/previewArt.frameHeight);
                previewArt.setGraphicSize(Std.int(Math.max(1,previewArt.frameWidth*ratio)),Std.int(Math.max(1,previewArt.frameHeight*ratio)));
                previewArt.updateHitbox();
                previewArt.setPosition(centerX+(centerW-previewArt.width)/2,viewY+viewH+20+(42-previewArt.height)/2);
                previewArt.antialiasing=true;
                previewArt.visible=true;
                previewArtMissing.visible=false;
            } catch (e:Dynamic) {
                previewArtMissing.text=fit("Texture missing: "+weekFile.texture,previewArtMissing.fieldWidth,12);
            }
        }
        changeDifficulty(0);
        refreshRoleHighlight();
    }

    function changeDifficulty(delta:Int):Void {
        if (weekFile==null || weekFile.difficulties.length==0) return;
        previewDifficulty=(previewDifficulty+delta+weekFile.difficulties.length)%weekFile.difficulties.length;
        diffLabel.text=fit(weekFile.difficulties[previewDifficulty].toUpperCase(),diffLabel.fieldWidth,13);
    }

    function nudgePortrait(dx:Int,dy:Int):Void {
        if (!portraitAvailable[curTypeSelected] || portraitDraft()) return;
        var p=portraits[curTypeSelected];
        p.offsets[0]=Std.int(Math.max(-50000,Math.min(50000,p.offsets[0]+dx)));
        p.offsets[1]=Std.int(Math.max(-50000,Math.min(50000,p.offsets[1]+dy)));
        updatePortraitPreviewOffset(curTypeSelected);
        offsetXInput.text=Std.string(p.offsets[0]);
        offsetYInput.text=Std.string(p.offsets[1]);
        refreshRoleHighlight();
    }

    function handleOffsets(elapsed:Float):Void {
        var key=FlxG.keys.pressed.LEFT?0:FlxG.keys.pressed.RIGHT?1:
            FlxG.keys.pressed.UP?2:FlxG.keys.pressed.DOWN?3:-1;
        if (key<0 || !portraitMode || portraitDraft()) {holdKey=-1;return;}
        var first=key!=holdKey;
        if (first) {holdKey=key;holdAge=0;repeatAge=0;}
        else {holdAge+=elapsed;repeatAge+=elapsed;}
        if (first || (holdAge>=0.28 && repeatAge>=0.045)) {
            repeatAge=0;
            var step=FlxG.keys.pressed.SHIFT?10:1;
            nudgePortrait(key==0?step:key==1?-step:0,key==2?step:key==3?-step:0);
        }
    }

    function validateWeek():Void {
        if (weekDraft() || songDraft()) {message("Apply the week and track forms first",true); return;}
        chartMatches=[];
        var missing=0;
        var total=0;
        for (song in weekFile.songs) {
            var available=0;
            for (diff in weekFile.difficulties) {
                var key="charts/"+song.toLowerCase()+"/"+Highscore.formatSong(song,diff);
                var exists=assetExists("data/"+key.toLowerCase()+".json");
                total++;
                if (exists) available++;
                else {missing++;Logger.log("Week Editor missing chart: "+key);}
            }
            chartMatches.push(available+"/"+weekFile.difficulties.length+" CHARTS"+(available==weekFile.difficulties.length?" OK":" MISSING"));
        }
        var missingArt=0;
        if (!assetExists("images/storymenu/"+weekFile.texture+".png")) missingArt++;
        for (diff in weekFile.difficulties) if (!assetExists("images/difficulties/"+diff+".png")) missingArt++;
        for (i in 0...3) if (weekFile.characters[i]!="" && !portraitSprites[i].visible) missingArt++;
        renderTracks();
        message((total-missing)+"/"+total+" charts found | "+missingArt+" missing preview assets",missing>0||missingArt>0);
    }

    function saveWeek():Void {
        if (weekFile==null || _file!=null) return;
        if (weekDraft() || songDraft()) {message("Apply or reset week and track edits before saving",true);return;}
        if (weekFile.songs.length==0) {message("A week needs at least one song",true);return;}
        for (song in weekFile.songs) if (!safeId(song)) {message("Invalid song name: "+song,true);return;}
        if (weekFile.difficulties.length==0 || !safeId(weekFile.texture,true) || weekFile.name.trim()=="") {
            message("Week name, texture and difficulties are required",true);return;
        }
        for (d in weekFile.difficulties) if (!safeId(d)) {message("Invalid difficulty: "+d,true);return;}
        for (id in weekFile.characters) if (id!="" && !safeId(id,true)) {message("Invalid character ID",true);return;}
        saveSnapshot=weekSnapshot();
        startSave("save-week",haxe.Json.stringify(weekFile,null,"\t"),safeFilename(weekName)+".json");
    }

    function saveCharacter():Void {
        if (weekFile==null || _file!=null || weekFile.characters[curTypeSelected]=="") {
            message("Set the menu character ID first",true);return;
        }
        if (portraitDraft() || !portraitAvailable[curTypeSelected] || !portraitSprites[curTypeSelected].visible) {
            message("Apply a valid portrait before saving",true);return;
        }
        saveSlot=curTypeSelected;
        var id=weekFile.characters[saveSlot];
        for (i in 0...3) if (i!=saveSlot && weekFile.characters[i]==id && portraitDirty(i)
            && portraitSnapshot(i)!=portraitSnapshot(saveSlot)) {
            message("Same portrait ID has different unsaved edits; revert other slot first",true);
            return;
        }
        saveSnapshot=portraitSnapshot(saveSlot);
        startSave("save-portrait",haxe.Json.stringify(portraits[saveSlot],null,"\t"),
            safeFilename(weekFile.characters[saveSlot].split("/").pop())+".json");
    }

    function safeFilename(name:String):String {
        var s=~/[^A-Za-z0-9_.-]/g.replace(name,"-");
        return s=="" || s=="." || s==".." ? "week" : s;
    }

    function startSave(mode:String,content:String,name:String):Void {
        clearFocus();
        fileMode=mode;
        _file=new FileReference();
        _file.addEventListener(Event.COMPLETE,onSaveComplete);
        _file.addEventListener(Event.CANCEL,onFileCancel);
        _file.addEventListener(IOErrorEvent.IO_ERROR,onFileError);
        uiRoot.active=false;
        try {_file.save(content,name);} catch (e:Dynamic) {cleanFile();message("Cannot save: "+e,true);}
    }

    function importFile(mode:String):Void {
        if (_file!=null) return;
        if (mode=="week") askDiscard("Import another week?",function() browseFile("week"));
        else if (weekFile.characters[curTypeSelected]=="") message("Set the menu character ID first",true);
        else if (portraitDraft() || portraitDirty(curTypeSelected))
            askConfirmation("Replace this unsaved portrait?",function() browseFile("portrait"));
        else browseFile("portrait");
    }

    function browseFile(mode:String):Void {
        clearFocus();
        fileMode=mode;
        _file=new FileReference();
        _file.addEventListener(Event.SELECT,onFileSelect);
        _file.addEventListener(Event.COMPLETE,onLoadComplete);
        _file.addEventListener(Event.CANCEL,onFileCancel);
        _file.addEventListener(IOErrorEvent.IO_ERROR,onFileError);
        uiRoot.active=false;
        try {
            if (!_file.browse([new FileFilter("JSON","*.json")])) {cleanFile();message("Import cancelled");}
        } catch (e:Dynamic) {cleanFile();message("Cannot open file: "+e,true);}
    }

    function onFileSelect(_:Event):Void {
        try {_file.load();} catch (e:Dynamic) {cleanFile();message("Cannot load file: "+e,true);}
    }

    function onLoadComplete(_:Event):Void {
        try {
            var name=_file.name;
            if (name==null || name=="") name="week.json";
            var mode=fileMode;
            _file.data.position=0;
            var raw:Dynamic=haxe.Json.parse(_file.data.readUTFBytes(_file.data.length));
            if (mode=="week") {
                var next=normalizeWeek(raw);
                cleanFile();
                var base=name.toLowerCase().endsWith(".json")?name.substr(0,name.length-5):name;
                openWeek(next,base,"Imported JSON",-1,true);
            } else {
                var next=normalizePortrait(raw);
                var atlas=getPortraitAtlas(next);
                if (!prefixExists(atlas,next.idle)) throw "Idle prefix has no atlas frames";
                if (!prefixExists(atlas,next.confirm)) throw "Confirm prefix has no atlas frames";
                cleanFile();
                portraits[curTypeSelected]=next;
                setPortraitPreviewBase(curTypeSelected,next);
                portraitAvailable[curTypeSelected]=true;
                // Imported data is a working copy of the slot, not its installed file.
                portraitBaseline[curTypeSelected]="";
                installPortrait(curTypeSelected,atlas);
                syncPortraitForm();
                refreshRoleHighlight();
                message("Portrait imported - save to its menu character ID");
            }
        } catch (e:Dynamic) {cleanFile();message("Invalid JSON: "+Std.string(e),true);}
    }

    function onSaveComplete(_:Event):Void {
        var mode=fileMode;
        if (mode=="save-week") savedWeek=saveSnapshot;
        else if (mode=="save-portrait" && saveSlot>=0) {
            for (i in 0...3) if (weekFile.characters[i]==weekFile.characters[saveSlot] && portraitSnapshot(i)==saveSnapshot)
                portraitBaseline[i]=saveSnapshot;
        }
        cleanFile();
        refreshRoleHighlight();
        message(mode=="save-week" && anyPortraitDirty() ? "Week saved; portraits still need saving" : "JSON saved");
    }

    function onFileCancel(_:Event):Void {cleanFile();message("File dialog cancelled");}
    function onFileError(_:IOErrorEvent):Void {cleanFile();message("File operation failed",true);}

    function cleanFile():Void {
        if (_file==null) return;
        _file.removeEventListener(Event.SELECT,onFileSelect);
        _file.removeEventListener(Event.COMPLETE,onLoadComplete);
        _file.removeEventListener(Event.COMPLETE,onSaveComplete);
        _file.removeEventListener(Event.CANCEL,onFileCancel);
        _file.removeEventListener(IOErrorEvent.IO_ERROR,onFileError);
        _file=null;
        fileMode="";
        if (uiRoot!=null) uiRoot.active=true;
    }

    function clearFocus():Void {for (f in inputs) if (f!=null) f.hasFocus=false;}
    function focused():Bool {for (f in inputs) if (f!=null && f.hasFocus) return true;return false;}

    function dirtyWeek():Bool {
        return weekFile!=null && (weekSnapshot()!=savedWeek || weekDraft() || songDraft());
    }

    function buildConfirm():Void {
        confirmGroup=new FlxGroup();
        add(confirmGroup);
        hud(new FlxSprite().makeGraphic(FlxG.width,FlxG.height,0xCD0B111B),confirmGroup);
        var w=500;
        var x=Std.int((FlxG.width-w)/2);
        var y=Std.int((FlxG.height-152)/2);
        box(x,y,w,152,Theme.PANEL,confirmGroup);
        label(x+16,y+12,w-32,"UNSAVED CHANGES",20,Theme.EVENT,confirmGroup);
        confirmText=label(x+16,y+50,w-32,"Discard edits?",15,Theme.TEXT,confirmGroup);
        button(x+16,y+98,228,34,"Cancel",closeConfirm,confirmGroup);
        button(x+256,y+98,228,34,"Discard",function() {
            var cb=confirmAction;
            closeConfirm();
            if (cb!=null) cb();
        },confirmGroup,"danger");
        confirmGroup.visible=confirmGroup.active=false;
    }

    function askConfirmation(title:String,cb:Void->Void):Void {
        clearFocus();
        holdKey=-1;
        confirmAction=cb;
        confirmText.text=fit(title,confirmText.fieldWidth,15);
        uiRoot.active=false;
        confirmGroup.visible=confirmGroup.active=true;
    }

    function askDiscard(title:String,cb:Void->Void):Void {
        if (dirtyWeek() || anyPortraitDirty() || portraitDraft()) askConfirmation(title,cb); else cb();
    }

    function closeConfirm():Void {
        confirmAction=null;
        confirmGroup.visible=confirmGroup.active=false;
        uiRoot.active=true;
    }

    function requestExit():Void {
        askDiscard("Leave without saving?",function() {
            leaving=true;
            clearFocus();
            FlxG.mouse.visible=false;
            system.StateTransition.switchTo(new states.editors.EditorMenuState());
            FlxG.sound.playMusic(TitleState.freakyMenu);
        });
    }

    function message(text:String,error:Bool=false):Void {
        if (statusText==null) return;
        statusText.color=error?Theme.DANGER:Theme.ACCENT;
        statusText.text=fit(text,statusText.fieldWidth,13);
        if (error) Logger.warn(text); else Logger.info(text);
    }

    override function update(elapsed:Float):Void {
        var wasFocused=focused();
        var wasModal=confirmGroup!=null && confirmGroup.visible;
        super.update(elapsed);
        if (!editorReady || leaving || _file!=null || system.StateTransition.isBusy()) return;
        if (confirmGroup.visible) {
            if (FlxG.keys.justPressed.ESCAPE) closeConfirm();
            return;
        }
        if (wasModal) return;
        if (searchText.text!=previousSearch) {
            previousSearch=searchText.text;
            browserFirst=0;
            filterLibrary();
        }
        var title=fit(weekFile.name+(dirtyWeek()?" *":"")+(anyPortraitDirty()||portraitDraft()?" +PORTRAIT*":""),
            titleText.fieldWidth,18);
        if (titleText.text!=title) titleText.text=title;
        var colorText=input_color.text.trim();
        var liveColor=FlxColor.fromString(colorText);
        var draftColor:Int=parseColor(weekFile.color);
        if (colorText=="") draftColor=0xFFF9CF51;
        else if (liveColor!=null) draftColor=liveColor;
        colorSwatch.color=draftColor;
        if (!portraitMode) previewBg.color=draftColor;
        else previewBg.color=parseColor(weekFile.color);
        var rgb:Int=previewBg.color;
        var luminance=((rgb>>16)&255)*0.299+((rgb>>8)&255)*0.587+(rgb&255)*0.114;
        for (t in portraitMissing) t.color=luminance>130 ? Theme.BG : Theme.TEXT;
        for (s in portraitSprites) if (s.visible && s.animation.curAnim!=null
            && s.animation.curAnim.name=="confirm" && s.animation.curAnim.finished) s.animation.play("idle",true);

        var mouse=FlxG.mouse.getScreenPosition(camHUD);
        var inLibrary=mouse.x>=10 && mouse.x<10+leftW && mouse.y>=panelY+96 && mouse.y<bottomY-95;
        var inTracks=mouse.x>=centerX && mouse.x<centerX+centerW && mouse.y>=tracksY+65 && mouse.y<bottomY-35;
        if (FlxG.mouse.wheel!=0) {
            if (inLibrary) {browserFirst-=FlxG.mouse.wheel;renderLibrary();}
            else if (inTracks) {songFirst-=FlxG.mouse.wheel;renderTracks();}
        }
        if (FlxG.mouse.justPressed) {
            if (inLibrary) for (row in libraryRows) {
                if (row.index>=0 && mouse.y>=row.bg.y && mouse.y<row.bg.y+row.bg.height) {
                    var index=row.index;
                    if (index!=selectedEntry)
                        askDiscard("Load another week?",function() openEntry(index));
                    break;
                }
            }
            if (inTracks) for (row in trackRows) {
                if (row.index>=0 && mouse.y>=row.bg.y && mouse.y<row.bg.y+row.bg.height) {
                    selectSong(row.index);break;
                }
            }
            if (portraitMode && mouse.x>=centerX && mouse.x<centerX+centerW && mouse.y>=viewY && mouse.y<viewY+viewH)
                selectRole(Std.int(Math.min(2,(mouse.x-centerX)*3/centerW)));
        }
        mouse.put();

        if (wasFocused || focused()) {
            holdKey=-1;
            if (FlxG.keys.justPressed.ESCAPE) {
                if (songInput.hasFocus) syncSongInput();
                clearFocus();
            } else if (FlxG.keys.justPressed.ENTER) clearFocus();
            return;
        }
        if (FlxG.keys.justPressed.ESCAPE) {requestExit();return;}
        if (FlxG.keys.pressed.CONTROL) {
            holdKey=-1;
            if (FlxG.keys.justPressed.S) {if (portraitMode) saveCharacter();else saveWeek();}
            else if (FlxG.keys.justPressed.Z) {if (FlxG.keys.pressed.SHIFT) redo();else undo();}
            else if (FlxG.keys.justPressed.Y) redo();
            return;
        }
        if (portraitMode) {
            if (FlxG.keys.justPressed.SPACE) playPortrait("confirm");
            if (FlxG.keys.justPressed.TAB) selectRole((curTypeSelected+1)%3);
            handleOffsets(elapsed);
        } else {
            holdKey=-1;
            if (FlxG.keys.justPressed.LEFT) changeDifficulty(-1);
            if (FlxG.keys.justPressed.RIGHT) changeDifficulty(1);
            if (FlxG.keys.justPressed.UP && selectedSong>0) selectSong(selectedSong-1);
            if (FlxG.keys.justPressed.DOWN && selectedSong+1<weekFile.songs.length) selectSong(selectedSong+1);
        }
    }

    override public function destroy():Void {
        clearFocus();
        cleanFile();
        confirmAction=null;
        super.destroy();
    }
}
