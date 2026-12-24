package states.editors.stage;

import flixel.FlxG;
import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.FlxBasic;
import flixel.group.FlxGroup;
import flixel.text.FlxText;
import flixel.ui.FlxButton;
import flixel.addons.ui.FlxUIInputText;
import flixel.addons.ui.FlxUICheckBox;
import flixel.addons.display.FlxBackdrop;
import flixel.math.FlxPoint;
import openfl.display.BitmapData;
import openfl.geom.Rectangle;
import openfl.net.FileReference;
import openfl.net.FileFilter;
import openfl.events.Event;
import openfl.events.IOErrorEvent;
import states.editors.charting.ChartEditorTheme as Theme;
import system.StageDocument;
import system.StageDocument.StageData;
import system.StageDocument.StageObject;
import system.StageDocument.StageAnimation;
import system.Stage;
import system.AssetCatalog;
import system.StageAssets;
using StringTools;

private typedef StageEntry = {
    var id:String;
    var source:String;
    var json:String;
    var script:String;
}

/** Visual authoring of HS Engine's declarative stages. Stage HScript remains gameplay-only. */
class StageEditorState extends MusicBeatState {
    var data:StageData;
    var stageID:String = "new-stage";
    var sourceLabel:String = "New stage";
    var scriptPath:String;
    var saved:String;
    var undoStack:Array<String> = [];
    var redoStack:Array<String> = [];
    var docSnapshot:String;
    var selected:Int = -1;
    var role:Int = 0;
    var animationIndex:Int = -1;
    var tab:Int = 0;
    var formBaseline:String = "";
    var firstRow:Int = 0;
    var leaving:Bool = false;
    var editorReady:Bool = false;

    var camGame:FlxCamera;
    var camHUD:FlxCamera;
    var backLayer:FlxGroup;
    var characterLayer:FlxGroup;
    var frontLayer:FlxGroup;
    var grid:FlxBackdrop;
    var sprites:Array<FlxSprite> = [];
    var previewErrors:Map<Int,String> = new Map();
    var characters:Array<Character> = [null,null,null];
    var characterIDs:Array<String> = ["bf","gf","dad"];
    var outline:Array<FlxSprite> = [];

    var uiRoot:FlxGroup;
    var panels:Array<FlxGroup> = [];
    var inputs:Map<String,FlxUIInputText> = new Map();
    var checks:Map<String,FlxUICheckBox> = new Map();
    var fieldTabs:Map<String,Int> = new Map();
    var rows:Array<FlxButton> = [];
    var roleButtons:Array<FlxButton> = [];
    var tabs:Array<FlxButton> = [];
    var title:FlxText;
    var sourceText:FlxText;
    var status:FlxText;
    var rowInfo:FlxText;
    var selectionText:FlxText;
    var animInfo:FlxText;
    var zoomText:FlxText;
    var undoButton:FlxButton;
    var redoButton:FlxButton;
    var leftW:Int;
    var rightW:Int;
    var rightX:Int;
    var viewX:Int;
    var viewY:Int = 106;
    var viewW:Int;
    var viewH:Int;
    var bottomY:Int;
    var snap:Bool = false;

    var dragging:Bool = false;
    var panning:Bool = false;
    var dragX:Float;
    var dragY:Float;
    var startX:Float;
    var startY:Float;
    var dragSnapshot:String;

    var modal:FlxGroup;
    var confirmText:FlxText;
    var confirmAction:Void->Void;
    var browser:FlxGroup;
    var browserSearch:FlxUIInputText;
    var browserRows:Array<FlxButton> = [];
    var browserInfo:FlxText;
    var entries:Array<StageEntry> = [];
    var filtered:Array<StageEntry> = [];
    var browserPage:Int = 0;
    var browserQuery:String = "";
    var imageBrowser:Bool = false;
    var cachedImages:Array<StageEntry>;
    var browserTitle:FlxText;
    var browserHint:FlxText;
    var _file:FileReference;
    var saveSnapshot:String;

    override function create():Void {
        if (FlxG.sound.music != null) FlxG.sound.music.stop();
        FlxG.mouse.visible = true;
        leftW = Std.int(StageDocument.clamp(FlxG.width * 0.19,190,242));
        rightW = Std.int(StageDocument.clamp(FlxG.width * 0.285,310,365));
        rightX = FlxG.width - rightW - 8;
        bottomY = FlxG.height - 37;
        viewX = leftW + 20;
        viewW = rightX - viewX - 10;
        viewH = bottomY - 43 - viewY;
        camGame = new FlxCamera(viewX,viewY,viewW,viewH);
        camGame.bgColor = 0xFF101A26;
        camHUD = new FlxCamera();
        camHUD.bgColor.alpha = 0;
        FlxG.cameras.reset(camGame);
        FlxG.cameras.add(camHUD);
        FlxCamera.defaultCameras = [camGame];
        var tile = new BitmapData(128,128,false,0xFF101A26);
        for (i in 0...4) {
            var c = i == 0 ? 0xFF30445B : 0xFF1B2A38;
            tile.fillRect(new Rectangle(i*32,0,1,128),c);
            tile.fillRect(new Rectangle(0,i*32,128,1),c);
        }
        grid = new FlxBackdrop(tile);
        grid.cameras = [camGame];
        add(grid);
        backLayer = gameGroup();
        characterLayer = gameGroup();
        frontLayer = gameGroup();
        for (i in 0...4) {
            var line = new FlxSprite().makeGraphic(1,1,Theme.ACCENT);
            line.origin.set(0,0);
            line.visible = false;
            line.cameras = [camGame];
            outline.push(line);
            add(line);
        }
        uiRoot = new FlxGroup();
        add(uiRoot);
        data = StageDocument.blank();
        buildUI();
        buildBrowser();
        buildConfirm();
        installDocument(data,"new-stage","New stage",null);
        editorReady = true;
        Logger.info("Stage Editor ready");
        super.create();
    }

    function gameGroup():FlxGroup {
        var g = new FlxGroup();
        g.cameras = [camGame];
        add(g);
        return g;
    }

    function hud<T:FlxBasic>(item:T,g:FlxGroup):T {
        item.cameras = [camHUD];
        g.add(item);
        return item;
    }
    function box(x:Int,y:Int,w:Int,h:Int,g:FlxGroup,fill:Int = Theme.PANEL):FlxSprite
        return hud(Theme.box(x,y,w,h,fill),g);
    function label(x:Float,y:Float,w:Float,value:String,g:FlxGroup,size:Int = 13,color:Int = Theme.TEXT):FlxText {
        var t = Theme.text(x,y,w,value,size,color);
        t.wordWrap = false;
        return hud(t,g);
    }
    function button(x:Float,y:Float,w:Int,h:Int,value:String,cb:Void->Void,g:FlxGroup,kind:String = "normal",size:Int = 13):FlxButton {
        return hud(Theme.button(x,y,w,h,value,function() {
            if (!leaving && _file == null && !system.StateTransition.isBusy()) cb();
        },kind,size),g);
    }
    function field(key:String,caption:String,x:Int,y:Int,w:Int,g:FlxGroup,t:Int):Void {
        label(x,y,w,caption,g,11,Theme.MUTED);
        var f = hud(Theme.input(x,y+15,w,"",14),g);
        inputs.set(key,f);
        fieldTabs.set(key,t);
    }
    function check(key:String,caption:String,x:Int,y:Int,w:Int,g:FlxGroup,t:Int):Void {
        checks.set(key,hud(Theme.check(x,y,caption,w),g));
        fieldTabs.set(key,t);
    }
    function setField(key:String,value:Dynamic):Void inputs.get(key).text = Std.string(value);
    function getField(key:String):String return inputs.get(key).text.trim();
    function setCheck(key:String,value:Bool):Void checks.get(key).checked = value;
    function checked(key:String):Bool return checks.get(key).checked;

    function buildUI():Void {
        box(0,0,FlxG.width,63,uiRoot,Theme.BG);
        label(12,6,235,"STAGE EDITOR",uiRoot,22);
        title = label(12,35,245,"",uiRoot,12,Theme.ACCENT);
        var x = 263;
        button(x,15,68,31,"New",function() askDiscard("Create a new stage?",newStage),uiRoot); x += 74;
        button(x,15,80,31,"Open",openBrowser,uiRoot); x += 86;
        button(x,15,82,31,"Import",function() askDiscard("Import another stage?",importFile),uiRoot); x += 88;
        button(x,15,102,31,"Save JSON",saveFile,uiRoot,"primary"); x += 108;
        undoButton = button(x,15,70,31,"Undo",undo,uiRoot); x += 76;
        redoButton = button(x,15,70,31,"Redo",redo,uiRoot);
        button(FlxG.width-91,15,79,31,"ESC Back",requestExit,uiRoot);

        box(8,70,leftW,bottomY-70,uiRoot);
        label(17,77,leftW-18,"SCENE / LAYERS",uiRoot,16);
        // Role rows are independent from the JSON object array.
        for (i in 0...3) {
            var r = i;
            roleButtons.push(button(17,106+i*29,leftW-18,25,"",function() chooseRole(r),uiRoot,"tab",12));
        }
        label(17,196,leftW-18,"STAGE OBJECTS",uiRoot,12,Theme.MUTED);
        rowInfo = label(17,215,leftW-18,"",uiRoot,11,Theme.ACCENT);
        var rowCount = Std.int(Math.max(3,Math.floor((bottomY-117-239)/28)));
        for (i in 0...rowCount) {
            var n = i;
            rows.push(button(17,239+i*28,leftW-18,25,"",function() {
                if (firstRow+n < data.objects.length) chooseObject(firstRow+n);
            },uiRoot,"tab",12));
        }
        var halfLeft = Std.int((leftW-24)/2);
        button(17,bottomY-112,halfLeft,25,"Prev",function() pageRows(-rows.length),uiRoot);
        button(23+halfLeft,bottomY-112,halfLeft,25,"Next",function() pageRows(rows.length),uiRoot);
        button(17,bottomY-81,leftW-18,30,"+ Add sprite",addObject,uiRoot,"primary");
        button(17,bottomY-45,halfLeft,29,"Duplicate",duplicateObject,uiRoot);
        button(23+halfLeft,bottomY-45,halfLeft,29,"Delete",deleteObject,uiRoot,"danger");

        box(viewX,70,viewW,32,uiRoot,Theme.PANEL);
        selectionText = label(viewX+8,78,viewW-240,"VIEWPORT",uiRoot,12,Theme.ACCENT);
        button(viewX+viewW-220,74,45,24,"-",function() setZoom(camGame.zoom/1.2),uiRoot);
        zoomText = label(viewX+viewW-170,78,66,"",uiRoot,12);
        button(viewX+viewW-105,74,43,24,"+",function() setZoom(camGame.zoom*1.2),uiRoot);
        button(viewX+viewW-57,74,51,24,"Fit",fitCamera,uiRoot,"normal",12);
        box(viewX,bottomY-39,viewW,39,uiRoot);
        button(viewX+5,bottomY-33,94,27,"Focus",focusSelected,uiRoot);
        var snapButton:FlxButton = null;
        snapButton = button(viewX+104,bottomY-33,96,27,"Snap OFF",function() {
            snap = !snap; snapButton.label.text = snap ? "Snap ON" : "Snap OFF";
        },uiRoot);
        var gridButton:FlxButton = null;
        gridButton = button(viewX+205,bottomY-33,94,27,"Grid ON",function() {
            grid.visible = !grid.visible; gridButton.label.text = grid.visible ? "Grid ON" : "Grid OFF";
        },uiRoot);
        label(viewX+307,bottomY-28,viewW-310,"IJKL / Space+drag  Q/E: zoom",uiRoot,11,Theme.MUTED);

        box(rightX,70,rightW,bottomY-70,uiRoot);
        var names = ["Object","Stage","Animation"];
        var tw = Std.int((rightW-24)/3);
        for (i in 0...3) {
            var t = i;
            tabs.push(button(rightX+8+i*(tw+4),77,tw,28,names[i],function() switchTab(t),uiRoot,"tab",12));
            var group = new FlxGroup();
            uiRoot.add(group);
            panels.push(group);
        }
        buildObjectPanel();
        buildStagePanel();
        buildAnimationPanel();
        box(0,bottomY+4,FlxG.width,33,uiRoot,Theme.BG);
        status = label(12,bottomY+11,FlxG.width-24,"",uiRoot,13,Theme.MUTED);
    }

    function buildObjectPanel():Void {
        var g = panels[0];
        var x = rightX+12;
        var w = rightW-24;
        var h = Std.int((w-10)/2);
        field("name","OBJECT ID / getObject(id)",x,114,w,g,0);
        field("image","IMAGE PATH (no .png)",x,161,w-79,g,0);
        button(x+w-73,176,73,25,"Browse",openImages,g,"normal",12);
        field("x","X",x,208,h,g,0); field("y","Y",x+h+10,208,h,g,0);
        field("sx","SCALE X",x,255,h,g,0); field("sy","SCALE Y",x+h+10,255,h,g,0);
        field("px","PARALLAX X",x,302,h,g,0); field("py","PARALLAX Y",x+h+10,302,h,g,0);
        field("alpha","ALPHA (0 - 1)",x,349,h,g,0); field("angle","ANGLE",x+h+10,349,h,g,0);
        check("foreground","Foreground",x,400,h,g,0);
        check("aa","Antialiasing",x+h+10,400,h,g,0);
        check("visible","Visible",x,432,h,g,0);
        check("flipX","Flip X",x+h+10,432,h,g,0);
        check("flipY","Flip Y",x,464,h,g,0);
        button(x,502,h,29,"Move earlier",function() reorder(-1),g);
        button(x+h+10,502,h,29,"Move later",function() reorder(1),g);
        button(x,bottomY-44,w,31,"Apply Object",apply,g,"primary");
        label(x,541,w,"Foreground draws over characters.",g,11,Theme.MUTED);
    }

    function buildStagePanel():Void {
        var g = panels[1];
        var x = rightX+12;
        var w = rightW-24;
        var h = Std.int((w-10)/2);
        field("stageID","STAGE ID / JSON FILENAME",x,114,w,g,1);
        field("defaultZoom","DEFAULT CAMERA ZOOM",x,161,w,g,1);
        var names = ["PLAYER","GF","OPPONENT"];
        for (i in 0...3) {
            var y = 212+i*100;
            field("char"+i,names[i]+" PREVIEW CHARACTER ID",x,y,w,g,1);
            field("roleX"+i,"X",x,y+44,h,g,1); field("roleY"+i,"Y",x+h+10,y+44,h,g,1);
        }
        sourceText = label(x,516,w,"",g,11,Theme.EVENT);
        label(x,539,w,"Cast IDs are preview only.",g,11,Theme.MUTED);
        button(x,bottomY-44,w,31,"Apply Stage",apply,g,"primary");
    }

    function buildAnimationPanel():Void {
        var g = panels[2];
        var x = rightX+12;
        var w = rightW-24;
        var h = Std.int((w-10)/2);
        animInfo = label(x,115,w,"",g,14,Theme.ACCENT);
        button(x,141,h,27,"Previous",function() cycleAnimation(-1),g);
        button(x+h+10,141,h,27,"Next",function() cycleAnimation(1),g);
        field("anim","ANIMATION ID",x,179,w,g,2);
        field("prefix","SPARROW XML PREFIX",x,226,w,g,2);
        field("fps","FPS",x,273,h,g,2);
        check("loop","Loop",x+h+10,290,h,g,2);
        field("indices","INDICES (comma separated / optional)",x,320,w,g,2);
        check("startup","Play on stage load",x,367,w,g,2);
        button(x,405,h,29,"+ New",newAnimation,g);
        button(x+h+10,405,h,29,"Delete",deleteAnimation,g,"danger");
        button(x,443,h,29,"Play",playAnimation,g);
        button(x+h+10,443,h,29,"Stop",function() {
            var s = selectedSprite();
            if (s != null) s.animation.pause();
        },g);
        label(x,487,w,"Animated sprites use PNG + XML.",g,11,Theme.MUTED);
        button(x,bottomY-44,w,31,"Apply Animation",apply,g,"primary");
    }

    function short(text:String,n:Int):String {
        if (text == null) return "";
        return text.length > n ? text.substr(0,n-3)+"..." : text;
    }
    function message(value:String,error:Bool = false):Void {
        status.text = short(value,Std.int((FlxG.width-24)/8));
        status.color = error ? Theme.DANGER : Theme.ACCENT;
        if (error) Logger.warn("Stage editor: "+value); else Logger.info("Stage editor: "+value);
    }
    function signature():String {
        var keys = [for (k in fieldTabs.keys()) if (fieldTabs.get(k)==tab) k];
        keys.sort(Reflect.compare);
        return haxe.Json.stringify([for (k in keys) inputs.exists(k)
            ? inputs.get(k).text : Std.string(checks.get(k).checked)]);
    }
    function hasDraft():Bool return signature()!=formBaseline;
    function snapshot():String return haxe.Json.stringify({id:stageID,stage:data});
    function dirty():Bool return docSnapshot!=saved || hasDraft();
    function clearFocus():Void {
        for (f in inputs) f.hasFocus=false;
        if (browserSearch!=null) browserSearch.hasFocus=false;
    }
    function focused():Bool {
        for (f in inputs) if (f.hasFocus) return true;
        return browserSearch!=null && browserSearch.hasFocus;
    }
    function refreshTitle():Void {
        var next = short(stageID,25)+(dirty() ? " *" : "");
        if (title.text!=next) title.text=next;
        undoButton.alpha = undoStack.length>0 || hasDraft() ? 1 : 0.5;
        redoButton.alpha = redoStack.length>0 ? 1 : 0.5;
    }
    function checkpoint(before:String):Void {
        var after = snapshot();
        if (before!=after) {
            undoStack.push(before);
            if (undoStack.length>60) undoStack.shift();
            redoStack=[];
        }
        docSnapshot=after;
        refreshTitle();
    }
    function restore(serialized:String):Void {
        var raw:Dynamic=haxe.Json.parse(serialized);
        data=StageDocument.parse(haxe.Json.stringify(raw.stage));
        stageID=raw.id;
        docSnapshot=snapshot();
        if (selected>=data.objects.length) selected=data.objects.length-1;
        animationIndex=-1;
        rebuildScene();
        syncForm();
    }
    function undo():Void {
        clearFocus();
        if (hasDraft()) {syncForm();message("Unapplied input reverted");return;}
        if (undoStack.length==0) return;
        redoStack.push(docSnapshot);
        restore(undoStack.pop());
        message("Undo");
    }
    function redo():Void {
        if (hasDraft() || redoStack.length==0) return;
        undoStack.push(docSnapshot);
        restore(redoStack.pop());
        message("Redo");
    }

    function current():StageObject return selected>=0 && selected<data.objects.length ? data.objects[selected] : null;
    function selectedSprite():FlxSprite return selected>=0 ? sprites[selected] : characters[role];
    function currentAnimation():StageAnimation {
        var o=current();
        return o!=null && o.animation!=null && animationIndex>=0 && animationIndex<o.animation.length
            ? o.animation[animationIndex] : null;
    }

    function installDocument(next:StageData,id:String,source:String,script:String):Void {
        clearFocus();
        data=next;
        stageID=id;
        sourceLabel=source;
        scriptPath=script;
        selected=data.objects.length>0 ? 0 : -1;
        role=0;
        tab=selected>=0 ? 0 : 1;
        animationIndex=-1;
        firstRow=0;
        undoStack=[];
        redoStack=[];
        docSnapshot=snapshot();
        saved=docSnapshot;
        rebuildScene();
        syncForm();
        fitCamera();
        var note=script!=null ? " | HScript runs in PlayState only" : "";
        message("Loaded "+id+" | "+data.objects.length+" objects"+note);
    }

    function destroyGroup(g:FlxGroup):Void {
        var old=g.members.copy();
        g.clear();
        for (m in old) if (m!=null) m.destroy();
    }
    function makeObject(i:Int):FlxSprite {
        var obj=data.objects[i];
        try {
            var s=Stage.createSprite(obj);
            previewErrors.remove(i);
            s.cameras=[camGame];
            s.ID=i;
            return s;
        } catch (e:Dynamic) {
            previewErrors.set(i,Std.string(e));
            Logger.warn("Stage preview: "+obj.name+" | "+e);
            var stack=haxe.CallStack.toString(haxe.CallStack.exceptionStack());
            if (stack!=null && stack!="") Logger.debug(stack);
            var s=new FlxSprite().makeGraphic(110,70,0xFFE66881);
            s.setPosition(obj.position[0],obj.position[1]);
            s.scrollFactor.set(obj.scrollFactorX==null ? obj.scrollFactor : obj.scrollFactorX,
                obj.scrollFactorY==null ? obj.scrollFactor : obj.scrollFactorY);
            s.alpha=0.65;
            s.cameras=[camGame];
            return s;
        }
    }
    function reorderLayers():Void {
        backLayer.clear();
        frontLayer.clear();
        for (i in 0...sprites.length) {
            if (data.objects[i].layer==1) frontLayer.add(sprites[i]); else backLayer.add(sprites[i]);
        }
    }
    function rebuildObjects():Void {
        destroyGroup(backLayer);
        destroyGroup(frontLayer);
        sprites=[];
        previewErrors=new Map();
        for (i in 0...data.objects.length) sprites.push(makeObject(i));
        reorderLayers();
    }
    function rebuildCharacters():Void {
        destroyGroup(characterLayer);
        characters=[null,null,null];
        characterIDs=data.previewCharacters==null ? ["bf","gf","dad"] : data.previewCharacters.copy();
        // Matches the normal PlayState order: GF, player, opponent.
        for (r in [1,0,2]) {
            try {
                var c=new Character(0,0,characterIDs[r],r==0,true);
                c.cameras=[camGame];
                if (c.animation.getByName("idle")!=null) c.playAnim("idle",true);
                else if (c.animation.getByName("danceLeft")!=null) c.playAnim("danceLeft",true);
                else if (c.animationsArray.length>0) c.playAnim(c.animationsArray[0].anim,true);
                if (r==1 && characterIDs[r]!="nene") c.scrollFactor.set(0.95,0.95);
                characters[r]=c;
                characterLayer.add(c);
            } catch (e:Dynamic) {
                Logger.warn("Cannot preview character "+characterIDs[r]+": "+e);
            }
        }
        positionCharacters();
    }
    function positionCharacters():Void {
        for (r in 0...3) {
            var c=characters[r];
            if (c==null) continue;
            var p=StageDocument.rolePosition(data,r);
            c.setPosition(p[0]+c.characterOffset[0],p[1]+c.characterOffset[1]);
        }
    }
    function rebuildScene():Void {rebuildObjects();rebuildCharacters();}
    function replaceSprite(i:Int):Void {
        var old=sprites[i];
        backLayer.remove(old,true);
        frontLayer.remove(old,true);
        old.destroy();
        sprites[i]=makeObject(i);
        reorderLayers();
    }

    function refreshRows():Void {
        firstRow=Std.int(StageDocument.clamp(firstRow,0,Math.max(0,data.objects.length-rows.length)));
        for (i in 0...rows.length) {
            var index=firstRow+i;
            var b=rows[i];
            b.visible=b.active=index<data.objects.length;
            if (b.visible) {
                var o=data.objects[index];
                var pre=(previewErrors.exists(index) ? "! " : "")+(o.layer==1 ? "FG " : "BG ");
                b.label.text=short(pre+o.name,Std.int((leftW-24)/7.5));
                b.label.color=index==selected ? Theme.ACCENT : previewErrors.exists(index) ? Theme.DANGER : Theme.TEXT;
                b.color=index==selected ? 0xFF89C9C4 : Theme.TEXT;
            }
        }
        var labels=["PLAYER","GF","OPPONENT"];
        for (i in 0...3) {
            roleButtons[i].label.text=short(labels[i]+" / "+characterIDs[i],Std.int((leftW-24)/7.5));
            roleButtons[i].label.color=selected<0 && role==i ? Theme.ACCENT : Theme.TEXT;
            roleButtons[i].color=selected<0 && role==i ? 0xFF89C9C4 : Theme.TEXT;
        }
        rowInfo.text=data.objects.length==0 ? "No objects yet" :
            (firstRow+1)+"-"+Std.int(Math.min(firstRow+rows.length,data.objects.length))+" / "+data.objects.length;
    }
    function pageRows(delta:Int):Void {firstRow+=delta;refreshRows();}
    function showSelected():Void {
        if (selected<firstRow) firstRow=Std.int(Math.max(0,selected));
        else if (selected>=firstRow+rows.length) firstRow=selected-rows.length+1;
    }
    function syncForm():Void {
        clearFocus();
        var o=current();
        for (i in 0...panels.length) {
            panels[i].visible=i==tab;
            panels[i].active=i==tab && (i==1 || o!=null);
            tabs[i].label.color=i==tab ? Theme.ACCENT : Theme.TEXT;
            tabs[i].color=i==tab ? 0xFF89C9C4 : Theme.TEXT;
        }
        if (o!=null) {
            setField("name",o.name);setField("image",o.image);
            setField("x",o.position[0]);setField("y",o.position[1]);
            setField("sx",o.scaleX==null ? o.scale : o.scaleX);
            setField("sy",o.scaleY==null ? o.scale : o.scaleY);
            setField("px",o.scrollFactorX==null ? o.scrollFactor : o.scrollFactorX);
            setField("py",o.scrollFactorY==null ? o.scrollFactor : o.scrollFactorY);
            setField("alpha",o.alpha);setField("angle",o.angle==null ? 0 : o.angle);
            setCheck("foreground",o.layer==1);setCheck("aa",o.antialiasing);
            setCheck("visible",o.visible!=false);setCheck("flipX",o.flipX==true);setCheck("flipY",o.flipY==true);
        } else {
            for (k in ["name","image","x","y","sx","sy","px","py","alpha","angle"]) setField(k,"");
            for (k in ["foreground","aa","visible","flipX","flipY"]) setCheck(k,false);
        }
        setField("stageID",stageID);
        setField("defaultZoom",data.defaultCamZoom);
        for (r in 0...3) {
            var p=StageDocument.rolePosition(data,r);
            setField("roleX"+r,p[0]);setField("roleY"+r,p[1]);setField("char"+r,characterIDs[r]);
        }
        sourceText.text=short(sourceLabel+(scriptPath!=null ? " + HScript" : ""),Std.int((rightW-24)/6));
        var a=currentAnimation();
        setField("anim",a==null ? "idle" : a.anim);
        setField("prefix",a==null ? "" : a.name);
        setField("fps",a==null ? 24 : a.fps);
        setField("indices",a==null || a.indices==null ? "" : a.indices.join(","));
        setCheck("loop",a==null || a.loop);
        setCheck("startup",a==null ? o==null || o.animation==null || o.animation.length==0 :
            o.startAnimation==a.anim || ((o.startAnimation==null || o.startAnimation=="") && animationIndex==0));
        animInfo.text=o==null ? "Select an object" : (a==null ? "New animation" : (animationIndex+1)+" / "+o.animation.length+"  "+short(a.anim,24));
        showSelected();refreshRows();
        selectionText.text=o==null ? "VIEW / "+["PLAYER","GF","OPPONENT"][role] :
            short(o.name+"  "+(o.layer==1 ? "FG" : "BG"),Std.int((viewW-245)/7));
        formBaseline=signature();
        refreshTitle();
    }

    function chooseObject(i:Int):Bool {
        if (!applyForm()) return false;
        if (selected==i && tab!=1) return true;
        selected=i;
        animationIndex=data.objects[i].animation!=null && data.objects[i].animation.length>0 ? 0 : -1;
        if (tab==1) tab=0;
        syncForm();
        if (previewErrors.exists(i)) message(data.objects[i].name+": "+previewErrors.get(i),true);
        return true;
    }
    function chooseRole(r:Int):Bool {
        if (!applyForm()) return false;
        selected=-1;role=r;tab=1;syncForm();
        return true;
    }
    function switchTab(t:Int):Void {
        if (!applyForm()) return;
        if (t!=1 && current()==null) {message("Select or add a stage object",true);return;}
        tab=t;
        if (t==2 && currentAnimation()==null && current().animation!=null && current().animation.length>0)
            animationIndex=0;
        syncForm();
    }
    function readNumber(key:String,low:Float=-100000,high:Float=100000):Float {
        var text=getField(key);
        if (!(~/^[+-]?(?:[0-9]+\.?[0-9]*|\.[0-9]+)$/.match(text))) throw "Invalid number: "+key;
        var v=Std.parseFloat(text);
        if (!Math.isFinite(v) || v<low || v>high) throw "Invalid range: "+key+" ("+low+" to "+high+")";
        return v;
    }
    function required(key:String):String {
        var value=getField(key);
        if (value=="") throw "Missing "+key;
        return value;
    }
    function apply():Void {
        // Explicit apply can create the first animation even when defaults did not change.
        if (applyForm(tab==2 && currentAnimation()==null) && !(selected>=0 && previewErrors.exists(selected)))
            message("Applied "+["object","stage","animation"][tab]);
    }
    function applyForm(force:Bool=false):Bool {
        if (!hasDraft() && !force) return true;
        var before=docSnapshot;
        try {
            switch(tab) {
                case 0:
                    var o=current();
                    if (o==null) return true;
                    // Validate all input before mutating the document.
                    var name=required("name");
                    if (StageDocument.uniqueName(data.objects,name,selected)!=name) throw "Object ID already exists";
                    var image=required("image");
                    var pos=[readNumber("x"),readNumber("y")];
                    var sx=readNumber("sx",0.01,100);
                    var sy=readNumber("sy",0.01,100);
                    var px=readNumber("px",-20,20);
                    var py=readNumber("py",-20,20);
                    var a=readNumber("alpha",0,1);
                    var angle=readNumber("angle",-3600,3600);
                    var reload=image!=o.image || previewErrors.exists(selected);
                    o.name=name;o.image=image;o.position=pos;
                    o.scale=sx;o.scrollFactor=px;
                    if (sx==sy) {Reflect.deleteField(o,"scaleX");Reflect.deleteField(o,"scaleY");}
                    else {o.scaleX=sx;o.scaleY=sy;}
                    if (px==py) {Reflect.deleteField(o,"scrollFactorX");Reflect.deleteField(o,"scrollFactorY");}
                    else {o.scrollFactorX=px;o.scrollFactorY=py;}
                    o.alpha=a;o.angle=angle;o.layer=checked("foreground")?1:0;
                    o.antialiasing=checked("aa");o.visible=checked("visible");
                    o.flipX=checked("flipX");o.flipY=checked("flipY");
                    if (reload) replaceSprite(selected);
                    else {Stage.applyTransform(sprites[selected],o);reorderLayers();}
                case 1:
                    var id=required("stageID");
                    if (!AssetCatalog.validRelative(id) || !(~/^[A-Za-z0-9_.-]+(?:\/[A-Za-z0-9_.-]+)*$/.match(id)))
                        throw "Use a valid stage ID (folder/name is allowed)";
                    var zoom=readNumber("defaultZoom",0.05,10);
                    var ids=[for (i in 0...3) required("char"+i)];
                    var positions=[for (i in 0...3) [readNumber("roleX"+i),readNumber("roleY"+i)]];
                    var reload=ids.join("|")!=characterIDs.join("|");
                    stageID=id;data.defaultCamZoom=zoom;
                    data.bfPosition=positions[0];data.gfPosition=positions[1];data.dadPosition=positions[2];
                    if (reload) data.previewCharacters=ids;
                    if (reload) rebuildCharacters();else positionCharacters();
                case 2:
                    var o=current();
                    if (o==null) return true;
                    var name=required("anim");
                    var prefix=required("prefix");
                    var fps=readNumber("fps",1,240);
                    if (fps!=Math.floor(fps)) throw "FPS must be an integer";
                    var indices:Array<Int>=[];
                    if (getField("indices")!="") for (part in getField("indices").split(",")) {
                        if (!(~/^[0-9]+$/.match(part.trim()))) throw "Indices must be non-negative integers";
                        var n=Std.parseInt(part.trim());if (n==null || n<0) throw "Invalid animation index";
                        indices.push(n);
                    }
                    var list=o.animation==null ? [] : o.animation;
                    for (i in 0...list.length) if (i!=animationIndex && list[i].anim==name) throw "Animation ID already exists";
                    var old=currentAnimation();
                    var oldName=old==null ? null : old.anim;
                    var a:StageAnimation=old==null ? {anim:name,name:prefix,fps:Std.int(fps),loop:checked("loop"),indices:indices} : old;
                    a.anim=name;a.name=prefix;a.fps=Std.int(fps);a.loop=checked("loop");a.indices=indices;
                    if (old==null) {list.push(a);animationIndex=list.length-1;}
                    o.animation=list;
                    if (checked("startup")) o.startAnimation=name;
                    else if (oldName!=null && o.startAnimation==oldName) Reflect.deleteField(o,"startAnimation");
                    replaceSprite(selected);
            }
        } catch (e:Dynamic) {message(Std.string(e),true);return false;}
        checkpoint(before);
        syncForm();
        if (selected>=0 && previewErrors.exists(selected)) message(previewErrors.get(selected),true);
        return true;
    }

    function addObject():Void {
        if (!applyForm()) return;
        var before=docSnapshot;
        var o=StageDocument.newObject(StageDocument.uniqueName(data.objects,"sprite"),"");
        o.position=[camGame.scroll.x+viewW/2,camGame.scroll.y+viewH/2];
        data.objects.push(o);
        selected=data.objects.length-1;
        sprites.push(makeObject(selected));
        reorderLayers();
        tab=0;animationIndex=-1;checkpoint(before);syncForm();
        message("Enter an image path then Apply Object. PNG or Sparrow PNG + XML.");
    }
    function duplicateObject():Void {
        if (current()==null || !applyForm()) return;
        var before=docSnapshot;
        var o:StageObject=cast haxe.Json.parse(haxe.Json.stringify(current()));
        o.name=StageDocument.uniqueName(data.objects,o.name);
        o.position=[o.position[0]+20,o.position[1]+20];
        data.objects.push(o);selected=data.objects.length-1;
        sprites.push(makeObject(selected));reorderLayers();
        animationIndex=-1;tab=0;checkpoint(before);syncForm();message("Duplicated "+o.name);
    }
    function deleteObject():Void {
        if (current()==null) return;
        // A placeholder with an incomplete image can still be deleted.
        askConfirmation("Delete "+short(current().name,32)+"?",function() {
            var before=docSnapshot;
            data.objects.splice(selected,1);
            selected=Std.int(Math.min(selected,data.objects.length-1));
            animationIndex=-1;
            if (selected<0) tab=1;
            rebuildObjects();checkpoint(before);syncForm();message("Object deleted");
        });
    }
    function reorder(delta:Int):Void {
        if (current()==null || !applyForm()) return;
        var next=selected+delta;
        if (next<0 || next>=data.objects.length) return;
        var before=docSnapshot;
        var o=data.objects[selected];
        data.objects[selected]=data.objects[next];data.objects[next]=o;
        var sprite=sprites[selected];
        sprites[selected]=sprites[next];sprites[next]=sprite;
        var oldError=previewErrors.get(selected);
        var nextError=previewErrors.get(next);
        previewErrors.remove(selected);previewErrors.remove(next);
        if (oldError!=null) previewErrors.set(next,oldError);
        if (nextError!=null) previewErrors.set(selected,nextError);
        sprites[selected].ID=selected;sprites[next].ID=next;
        selected=next;reorderLayers();checkpoint(before);syncForm();
        message("Layer order updated");
    }

    function newAnimation():Void {
        if (current()==null || !applyForm()) return;
        animationIndex=-1;syncForm();
        message("Enter the XML prefix and Apply Animation");
    }
    function cycleAnimation(delta:Int):Void {
        if (!applyForm()) return;
        var o=current();
        if (o==null || o.animation==null || o.animation.length==0) return;
        animationIndex=(animationIndex+delta+o.animation.length)%o.animation.length;
        syncForm();
    }
    function deleteAnimation():Void {
        var a=currentAnimation();
        if (a==null) return;
        var before=docSnapshot;
        var o=current();
        o.animation.splice(animationIndex,1);
        if (o.startAnimation==a.anim) Reflect.deleteField(o,"startAnimation");
        animationIndex=Std.int(Math.min(animationIndex,o.animation.length-1));
        if (o.animation.length==0) Reflect.deleteField(o,"animation");
        replaceSprite(selected);checkpoint(before);syncForm();message("Animation deleted");
    }
    function playAnimation():Void {
        if (!applyForm()) return;
        var s=selectedSprite();
        var a=currentAnimation();
        if (a!=null && s!=null && s.animation.getByName(a.anim)!=null) {s.animation.play(a.anim,true);s.animation.resume();}
        else message("No valid animation to preview",true);
    }

    function setZoom(z:Float):Void {
        camGame.zoom=StageDocument.clamp(z,0.08,4);
        zoomText.text=Math.round(camGame.zoom*100)+"%";
    }
    function fitCamera():Void {
        setZoom(Math.min(viewW/FlxG.width,viewH/FlxG.height)*data.defaultCamZoom);
        var pt=FlxPoint.get(640,360);
        camGame.focusOn(pt);pt.put();
    }
    function focusSelected():Void {
        var s=selectedSprite();
        if (s==null) return;
        var bounds=visualBounds(s,selected);
        var pt=FlxPoint.get(bounds[0]+bounds[2]/2,bounds[1]+bounds[3]/2);
        camGame.focusOn(pt);pt.put();
    }
    function updateOutline():Void {
        var s=selectedSprite();
        for (line in outline) line.visible=s!=null;
        if (s==null) return;
        var bounds=visualBounds(s,selected);
        var w=bounds[2];var h=bounds[3];
        var thickness=2/camGame.zoom;
        for (i in 0...4) {
            var line=outline[i];
            line.scrollFactor.set(s.scrollFactor.x,s.scrollFactor.y);
            line.scale.set(i<2 ? w : thickness,i<2 ? thickness : h);
            line.width=i<2 ? w : thickness;
            line.height=i<2 ? thickness : h;
            line.setPosition(bounds[0]+(i==3 ? w-thickness : 0),bounds[1]+(i==1 ? h-thickness : 0));
        }
    }
    function visualBounds(s:FlxSprite,index:Int):Array<Float> {
        var w=s.width;var h=s.height;
        var x=s.x;var y=s.y;
        if (index>=0 && !previewErrors.exists(index) && data.objects[index].positionMode!="topLeft") {
            w=s.width*Math.abs(s.scale.x);h=s.height*Math.abs(s.scale.y);
            x+=(s.width-w)/2;y+=(s.height-h)/2;
        }
        // Axis-aligned selection envelope; the actual sprite retains its rotation.
        if (s.angle!=0) {
            var a=s.angle*Math.PI/180;
            var rw=Math.abs(w*Math.cos(a))+Math.abs(h*Math.sin(a));
            var rh=Math.abs(w*Math.sin(a))+Math.abs(h*Math.cos(a));
            x+=(w-rw)/2;y+=(h-rh)/2;w=rw;h=rh;
        }
        return [x,y,Math.max(w,2),Math.max(h,2)];
    }
    function hitObject(i:Int):Bool {
        var s=sprites[i];
        if (!s.visible || s.alpha<=0) return false;
        var point=FlxG.mouse.getWorldPosition(camGame);
        var bounds=visualBounds(s,i);
        var x=point.x-camGame.scroll.x*(1-s.scrollFactor.x);
        var y=point.y-camGame.scroll.y*(1-s.scrollFactor.y);
        point.put();
        return x>=bounds[0] && x<=bounds[0]+bounds[2] && y>=bounds[1] && y<=bounds[1]+bounds[3];
    }
    function beginDrag(mx:Float,my:Float):Void {
        if (!applyForm()) return;
        if (FlxG.keys.pressed.SPACE) {panning=true;dragX=mx;dragY=my;return;}
        var hit=false;
        var i=sprites.length;
        while (i-- > 0) if (data.objects[i].layer==1 && hitObject(i)) {
            hit=chooseObject(i);break;
        }
        if (!hit) for (r in [2,0,1]) {
            var c=characters[r];
            if (c!=null && c.visible && FlxG.mouse.overlaps(c,camGame)) {hit=chooseRole(r);break;}
        }
        if (!hit) {
            i=sprites.length;
            while (i-- > 0) if (data.objects[i].layer==0 && hitObject(i)) {
                hit=chooseObject(i);break;
            }
        }
        dragX=mx;dragY=my;
        if (!hit) {panning=true;return;}
        var pos=selected>=0 ? data.objects[selected].position : StageDocument.rolePosition(data,role);
        startX=pos[0];startY=pos[1];dragSnapshot=docSnapshot;
        dragging=true;
    }
    function moveSelected(x:Float,y:Float):Void {
        var o=current();
        var pos=o==null ? StageDocument.rolePosition(data,role) : o.position;
        if (pos[0]==x && pos[1]==y) return;
        pos[0]=x;pos[1]=y;
        if (o!=null) {
            sprites[selected].setPosition(x,y);setField("x",x);setField("y",y);
        } else {
            positionCharacters();setField("roleX"+role,x);setField("roleY"+role,y);
        }
        formBaseline=signature();
    }
    function updateDrag(mx:Float,my:Float):Void {
        if (panning) {
            if (!FlxG.mouse.pressed) panning=false;
            else {
                camGame.scroll.x-=(mx-dragX)/camGame.zoom;
                camGame.scroll.y-=(my-dragY)/camGame.zoom;
                dragX=mx;dragY=my;
            }
        }
        if (!dragging) return;
        if (!FlxG.mouse.pressed) {
            dragging=false;checkpoint(dragSnapshot);syncForm();return;
        }
        var x=startX+(mx-dragX)/camGame.zoom;
        var y=startY+(my-dragY)/camGame.zoom;
        if (snap || FlxG.keys.pressed.SHIFT) {x=Math.round(x/10)*10;y=Math.round(y/10)*10;}
        moveSelected(Math.round(x*100)/100,Math.round(y*100)/100);
    }

    function newStage():Void installDocument(StageDocument.blank(),"new-stage","New stage",null);
    function catalog():Array<StageEntry> {
        var found:Map<String,StageEntry>=new Map();
        var all=AssetCatalog.modFiles("data/stages",["json","hx"],true)
            .concat(AssetCatalog.baseFiles("data/stages",["json","hx"],true));
        // Mods come first, then preload/shared/other libraries, like StageAssets.
        for (file in all) {
            var ext=haxe.io.Path.extension(file.relative);
            var id=file.relative.substr(0,file.relative.length-ext.length-1);
            var entry=found.get(id);
            if (entry==null) {
                entry={id:id,source:file.source,json:null,script:null};
                found.set(id,entry);
            }
            if (ext.toLowerCase()=="json" && entry.json==null) {
                entry.json=file.path;
                entry.source=file.source;
            } else if (ext.toLowerCase()=="hx" && entry.script==null) entry.script=file.path;
        }
        var result=[for (entry in found) entry];
        result.sort(function(a,b) return Reflect.compare(a.id.toLowerCase(),b.id.toLowerCase()));
        return result;
    }
    function buildBrowser():Void {
        browser=new FlxGroup();add(browser);
        hud(new FlxSprite().makeGraphic(FlxG.width,FlxG.height,0xD60B111B),browser);
        var w=Std.int(Math.min(620,FlxG.width-40));
        var x=Std.int((FlxG.width-w)/2);
        var y=Std.int((FlxG.height-504)/2);
        box(x,y,w,504,browser);
        browserTitle=label(x+16,y+12,w-32,"OPEN STAGE",browser,20);
        browserHint=label(x+16,y+46,w-32,"Search assets / enabled mods / ZIP archives",browser,12,Theme.MUTED);
        browserSearch=hud(Theme.input(x+16,y+66,w-32,"",15),browser);
        for (i in 0...9) {
            var row=i;
            browserRows.push(button(x+16,y+107+i*33,w-32,29,"",function() {
                var index=browserPage+row;
                if (index>=filtered.length) return;
                var entry=filtered[index];
                closeBrowser();
                if (imageBrowser) {
                    setField("image",entry.id);
                    message("Selected "+entry.id+" | Apply Object to update preview");
                } else askDiscard("Open "+short(entry.id,30)+"?",function() openEntry(entry));
            },browser,"tab",13));
        }
        browserInfo=label(x+16,y+409,w-32,"",browser,12,Theme.MUTED);
        button(x+16,y+449,100,33,"Previous",function(){browserPage-=9;renderBrowser();},browser);
        button(x+122,y+449,100,33,"Next",function(){browserPage+=9;renderBrowser();},browser);
        button(x+228,y+449,104,33,"Refresh",function(){
            if (imageBrowser) {cachedImages=null;openImages();}
            else openBrowser();
        },browser);
        button(x+w-120,y+449,104,33,"Cancel",closeBrowser,browser);
        browser.visible=browser.active=false;
    }
    function openBrowser():Void {
        imageBrowser=false;
        browserTitle.text="OPEN STAGE";
        browserHint.text="Search assets / enabled mods / ZIP archives";
        showBrowser(catalog());
    }

    function openImages():Void {
        if (current()==null) return;
        imageBrowser=true;
        browserTitle.text="CHOOSE IMAGE";
        browserHint.text="PNG assets / libraries / active mods / ZIP";
        if (cachedImages!=null) {showBrowser(cachedImages);return;}
        var found:Array<StageEntry>=[];
        var seen:Map<String,Bool>=new Map();
        for (entry in AssetCatalog.modFiles("images",["png"],true)) {
            var id=entry.relative.substr(0,entry.relative.length-4);
            if (!seen.exists(id)) {
                seen.set(id,true);
                found.push({id:id,source:entry.source,json:null,script:null});
            }
        }
        for (entry in AssetCatalog.baseFiles("images",["png"],true)) {
            // Explicit library keys keep previews and gameplay in sync even
            // when a mod or another asset library contains the same filename.
            var id=entry.library+":"+entry.relative.substr(0,entry.relative.length-4);
            if (!seen.exists(id)) {
                seen.set(id,true);
                found.push({id:id,source:entry.source,json:null,script:null});
            }
        }
        found.sort(function(a,b) return Reflect.compare(a.id.toLowerCase(),b.id.toLowerCase()));
        cachedImages=found;
        showBrowser(found);
    }
    function showBrowser(items:Array<StageEntry>):Void {
        clearFocus();entries=items;browserPage=0;browserQuery="";browserSearch.text="";
        filterBrowser();
        uiRoot.active=false;browser.visible=browser.active=true;
    }
    function closeBrowser():Void {
        clearFocus();browser.visible=browser.active=false;uiRoot.active=true;
    }
    function filterBrowser():Void {
        var query=browserSearch.text.toLowerCase().trim();
        filtered=entries.filter(function(e) return (e.id+" "+e.source).toLowerCase().indexOf(query)>=0);
        renderBrowser();
    }
    function renderBrowser():Void {
        browserPage=Std.int(StageDocument.clamp(browserPage,0,Math.max(0,filtered.length-browserRows.length)));
        for (i in 0...browserRows.length) {
            var b=browserRows[i];var index=browserPage+i;
            b.visible=b.active=index<filtered.length;
            if (b.visible) {
                var e=filtered[index];
                b.label.text=imageBrowser ? short(e.id,46)+"  |  "+short(e.source,20) :
                    short(e.id,32)+"  |  "+short(e.source,20)+"  |  "+(e.json==null ? "SCRIPT" : e.script==null ? "JSON" : "JSON + HX");
            }
        }
        browserInfo.text=filtered.length==0 ? (imageBrowser ? "No images found." : "No stages found in assets or active mods.") : filtered.length+(imageBrowser ? " images | " : " stages | ")+(browserPage+1)+" - "+Std.int(Math.min(filtered.length,browserPage+browserRows.length));
    }
    function reportLoadError(phase:String,error:Dynamic):Void {
        // Capture the exception stack before another UI/log operation runs.
        var stack=haxe.CallStack.toString(haxe.CallStack.exceptionStack());
        message(phase+": "+Std.string(error),true);
        if (stack!=null && stack!="") Logger.error("Stage editor / "+phase+"\n"+stack);
    }

    function installLoadedDocument(next:StageData,id:String,source:String,script:String):Bool {
        try {
            installDocument(next,id,source,script);
            return true;
        } catch (e:Dynamic) {
            reportLoadError("Stage preview failed ("+id+")",e);
            return false;
        }
    }

    function loadJSON(text:String,id:String,source:String,script:String):Bool {
        var next:StageData;
        try {
            next=StageDocument.parse(text);
        } catch (e:Dynamic) {
            reportLoadError("Invalid stage JSON ("+id+")",e);
            return false;
        }
        return installLoadedDocument(next,id,source,script);
    }

    function openEntry(e:StageEntry):Void {
        if (e.json==null) {
            if (installLoadedDocument(StageDocument.blank(),e.id,e.source,e.script))
                message("Script-only stage: empty JSON workspace. Existing .hx is not edited.",true);
            return;
        }
        var content:String;
        try {
            content=AssetCatalog.readText(e.json);
        } catch (err:Dynamic) {
            reportLoadError("Cannot read "+e.id,err);
            return;
        }
        loadJSON(content,e.id,e.source,e.script);
    }

    function buildConfirm():Void {
        modal=new FlxGroup();add(modal);
        hud(new FlxSprite().makeGraphic(FlxG.width,FlxG.height,0xD60B111B),modal);
        var w=506;var x=Std.int((FlxG.width-w)/2);var y=Std.int((FlxG.height-150)/2);
        box(x,y,w,150,modal);
        label(x+16,y+12,w-32,"CONFIRM CHANGES",modal,20,Theme.EVENT);
        confirmText=label(x+16,y+50,w-32,"",modal,13);
        button(x+16,y+97,230,33,"Cancel",closeConfirm,modal);
        button(x+260,y+97,230,33,"Discard / Continue",function(){
            var cb=confirmAction;closeConfirm();if(cb!=null)cb();
        },modal,"danger");
        modal.visible=modal.active=false;
    }
    function askConfirmation(title:String,cb:Void->Void):Void {
        clearFocus();confirmText.text=short(title,58);confirmAction=cb;
        uiRoot.active=false;modal.visible=modal.active=true;
    }
    function askDiscard(title:String,cb:Void->Void):Void {
        if (dirty()) askConfirmation(title+" Unsaved changes.",cb);else cb();
    }
    function closeConfirm():Void {
        modal.visible=modal.active=false;uiRoot.active=true;confirmAction=null;
    }

    function saveFile():Void {
        if (!applyForm()) return;
        for (o in data.objects) if (o.image=="") {message("Set the image path for "+o.name,true);return;}
        if (scriptPath!=null && data.objects.length==0) {
            askConfirmation("Export empty JSON alongside HScript?",startSave);
        } else {
            var broken=false;
            for (key in previewErrors.keys()) {broken=true;break;}
            if (broken) askConfirmation("Export with missing graphics / animations?",startSave);
            else startSave();
        }
    }
    function startSave():Void {
        clearFocus();
        saveSnapshot=docSnapshot;
        _file=new FileReference();
        _file.addEventListener(Event.COMPLETE,onSaveComplete);
        _file.addEventListener(Event.CANCEL,onFileCancel);
        _file.addEventListener(IOErrorEvent.IO_ERROR,onFileError);
        uiRoot.active=false;
        try {_file.save(StageDocument.stringify(data,true),stageID.split("/").pop()+".json");}
        catch(e:Dynamic){cleanFile();message("Save failed: "+e,true);}
    }
    function importFile():Void {
        clearFocus();_file=new FileReference();
        _file.addEventListener(Event.SELECT,onFileSelect);
        _file.addEventListener(Event.COMPLETE,onLoadComplete);
        _file.addEventListener(Event.CANCEL,onFileCancel);
        _file.addEventListener(IOErrorEvent.IO_ERROR,onFileError);
        uiRoot.active=false;
        try {if (!_file.browse([new FileFilter("Stage JSON","*.json")])) cleanFile();}
        catch(e:Dynamic){cleanFile();message("Import failed: "+e,true);}
    }
    function onFileSelect(_:Event):Void {
        try {_file.load();}catch(e:Dynamic){cleanFile();message("Import failed: "+e,true);}
    }
    function onLoadComplete(_:Event):Void {
        // File read, JSON validation and preview creation are separate phases.
        // This lets the logger report the actual failing operation.
        if (_file==null) return;
        var id:String="imported-stage";
        var content:String;
        try {
            var filename:String=_file.name;
            if (filename!=null && filename!="") {
                id=haxe.io.Path.withoutExtension(filename);
                id=~/[^A-Za-z0-9_.-]/g.replace(id,"-");
                if (id=="" || id=="." || id=="..") id="imported-stage";
            }
            var bytes=_file.data;
            if (bytes==null) throw "File has no data";
            bytes.position=0;
            content=bytes.readUTFBytes(bytes.length);
        } catch (e:Dynamic) {
            reportLoadError("Cannot read stage file",e);
            cleanFile();
            return;
        }
        cleanFile();
        loadJSON(content,id,"Imported JSON",null);
    }
    function onSaveComplete(_:Event):Void {
        saved=saveSnapshot;cleanFile();refreshTitle();
        message("JSON saved. Install in assets/data/stages/ or mods/<mod>/data/stages/; chart stage = "+stageID);
    }
    function onFileCancel(_:Event):Void {cleanFile();message("File dialog cancelled");}
    function onFileError(_:IOErrorEvent):Void {cleanFile();message("File operation failed",true);}
    function cleanFile():Void {
        if (_file==null) return;
        _file.removeEventListener(Event.COMPLETE,onLoadComplete);
        _file.removeEventListener(Event.COMPLETE,onSaveComplete);
        _file.removeEventListener(Event.SELECT,onFileSelect);
        _file.removeEventListener(Event.CANCEL,onFileCancel);
        _file.removeEventListener(IOErrorEvent.IO_ERROR,onFileError);
        _file=null;uiRoot.active=true;
    }
    function requestExit():Void {
        askDiscard("Leave Stage Editor?",function(){
            leaving=true;clearFocus();FlxG.mouse.visible=false;
            system.StateTransition.switchTo(new states.editors.EditorMenuState());
            FlxG.sound.playMusic(TitleState.freakyMenu);
        });
    }

    override function update(elapsed:Float):Void {
        var wasFocused=focused();
        var wasModal=modal.visible || browser.visible;
        super.update(elapsed);
        if (!editorReady || leaving || _file!=null || system.StateTransition.isBusy()) return;
        if (modal.visible) {
            if (FlxG.keys.justPressed.ESCAPE) closeConfirm();
            return;
        }
        if (browser.visible) {
            if (FlxG.keys.justPressed.ESCAPE) closeBrowser();
            else if (browserQuery!=browserSearch.text) {
                browserQuery=browserSearch.text;browserPage=0;filterBrowser();
            }
            return;
        }
        if (wasModal) return;
        var mouse=FlxG.mouse.getScreenPosition(camHUD);
        var inView=mouse.x>=viewX && mouse.x<viewX+viewW && mouse.y>=viewY && mouse.y<viewY+viewH;
        if (FlxG.mouse.wheel!=0 && !dragging && !panning) {
            if (inView) setZoom(camGame.zoom*Math.pow(1.15,FlxG.mouse.wheel));
            else if (mouse.x<leftW+8 && mouse.y>=239 && mouse.y<bottomY-115)
                pageRows(-FlxG.mouse.wheel);
        }
        if (FlxG.mouse.justPressed && inView) beginDrag(mouse.x,mouse.y);
        updateDrag(mouse.x,mouse.y);
        mouse.put();
        updateOutline();
        refreshTitle();
        if (dragging || panning || wasFocused || focused()) {
            if (FlxG.keys.justPressed.ENTER) apply();
            if (FlxG.keys.justPressed.ESCAPE) clearFocus();
            return;
        }
        if (FlxG.keys.justPressed.ESCAPE) requestExit();
        if (FlxG.keys.pressed.CONTROL) {
            if (FlxG.keys.justPressed.S) saveFile();
            if (FlxG.keys.justPressed.Z) {if (FlxG.keys.pressed.SHIFT) redo();else undo();}
            if (FlxG.keys.justPressed.Y) redo();
            if (FlxG.keys.justPressed.D) duplicateObject();
        } else {
            // Match Character Editor navigation. Move the viewport only; the
            // stage document, selected sprite and undo history stay unchanged.
            // Text inputs, modal dialogs and mouse dragging are handled above.
            var cameraSpeed=400*elapsed/camGame.zoom*(FlxG.keys.pressed.SHIFT ? 3 : 1);
            if (FlxG.keys.pressed.I) camGame.scroll.y-=cameraSpeed;
            if (FlxG.keys.pressed.K) camGame.scroll.y+=cameraSpeed;
            if (FlxG.keys.pressed.J) camGame.scroll.x-=cameraSpeed;
            if (FlxG.keys.pressed.L) camGame.scroll.x+=cameraSpeed;
            // Continuous, FPS-independent zoom, matching Character Editor.
            if (FlxG.keys.pressed.Q) setZoom(camGame.zoom*Math.pow(0.45,elapsed));
            if (FlxG.keys.pressed.E) setZoom(camGame.zoom*Math.pow(2.2,elapsed));
            if (FlxG.keys.justPressed.DELETE) deleteObject();
            if (FlxG.keys.justPressed.F) focusSelected();
            if (FlxG.keys.justPressed.ENTER) apply();
            var step=FlxG.keys.pressed.SHIFT ? 10 : 1;
            var dx=(FlxG.keys.justPressed.RIGHT ? step : 0)-(FlxG.keys.justPressed.LEFT ? step : 0);
            var dy=(FlxG.keys.justPressed.DOWN ? step : 0)-(FlxG.keys.justPressed.UP ? step : 0);
            if ((dx!=0 || dy!=0) && applyForm()) {
                var before=docSnapshot;
                var o=current();
                var pos=o==null ? StageDocument.rolePosition(data,role) : o.position;
                moveSelected(pos[0]+dx,pos[1]+dy);checkpoint(before);syncForm();
            }
        }
    }
    override public function destroy():Void {
        cleanFile();confirmAction=null;clearFocus();
        super.destroy();
    }
}
