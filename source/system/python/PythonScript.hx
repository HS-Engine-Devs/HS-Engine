package system.python;

#if sys
import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxSubState;
import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import haxe.ds.ObjectMap;
import game.Character;
import game.Note;
import game.ModchartMath;
import states.PlayState;
import system.AssetCatalog;
import system.ModSupport.ModScriptSubstate;
using StringTools;

private typedef StrumOrigin = { var x:Float; var y:Float; var angle:Float; var alpha:Float; var scaleX:Float; var scaleY:Float; var visible:Bool; }
private typedef NoteWave = { var ownerId:Int; var amplitude:Float; var wavelength:Float; var phase:Float; }
private typedef NoteEffect = { var ownerId:Int; var amount:Float; var duration:Float; var mode:String; }
private typedef PropertyRef = { var target:Dynamic; var field:String; }

/** Each .py file owns a namespace, sprites and tweens. No Flixel object is
    serialized recursively or passed to Python; only bounded snapshots. */
class PythonScript {
    static var nextId:Int = 1;
    static var origins:ObjectMap<FlxSprite,StrumOrigin> = new ObjectMap();
    static var waves:Map<String,NoteWave> = new Map();
    static var wavesActive:Bool = false;
    static var modifiers:Map<String,NoteEffect> = new Map();
    static var modifiersActive:Bool = false;
    static final spriteFields:Array<String> = ["x","y","angle","alpha","visible","flipX","flipY",
        "scale.x","scale.y","scrollFactor.x","scrollFactor.y"];
    static final cameraFields:Array<String> = ["x","y","angle","alpha","zoom","visible"];
    static final timingFields:Array<String> = ["curStep","curBeat","curSection","mustHitSection","altAnim",
        "timeSignatureNumerator","timeSignatureDenominator","beatInBar","barInSection",
        "chartSeekTarget","isChartSeeking","inCutscene","daRating","daBf"];

    public var path(default,null):String;
    public var lastCallOK(default,null):Bool = true;
    var id:Int;
    var owner:FlxState;
    var game:PlayState;
    var hooks:Map<String,Bool> = new Map();
    var vars:Map<String,Dynamic> = new Map();
    var sprites:Map<String,FlxSprite> = new Map();
    var tweens:Map<String,FlxTween> = new Map();
    var failedHooks:Map<String,Bool> = new Map();
    var switcher:String->Bool;
    var closed:Bool = false;
    var workerLoaded:Bool = false;

    public function new(path:String, owner:FlxState, ?switcher:String->Bool) {
        this.path = path;
        this.owner = owner;
        this.switcher = switcher;
        game = Std.isOfType(owner, PlayState) ? cast owner : null;
        id = nextId++;
    }

    public static function registerStrum(sprite:FlxSprite, x:Float, y:Float, alpha:Float):Void {
        origins.set(sprite, {x:x,y:y,angle:sprite.angle,alpha:alpha,
            scaleX:sprite.scale.x,scaleY:sprite.scale.y,visible:sprite.visible});
    }

    /** A noteskin can change native scale without changing the lane layout. */
    public static function refreshStrumScale(sprite:FlxSprite):Void {
        var origin = origins.get(sprite);
        if (origin != null) {
            origin.scaleX = sprite.scale.x;
            origin.scaleY = sprite.scale.y;
        }
    }

    public static function clearStrums():Void {
        origins = new ObjectMap();
        waves = new Map();
        wavesActive = false;
        modifiers = new Map();
        modifiersActive = false;
    }

    /** Native per-note modifier: no Python IPC per note, and zero at hit time. */
    public static function noteWaveX(note:Note, time:Float):Float {
        if (!wavesActive) return 0;
        var wave = waves.get((note.mustPress ? "player" : "opponent") + ":" + note.noteData);
        if (wave == null) return 0;
        var phase = 2 * Math.PI * (note.strumTime - time) / wave.wavelength;
        return wave.amplitude * (Math.sin(phase + wave.phase) - Math.sin(wave.phase));
    }

    /** Native visual effects; never touch note time, input, length, Y or clipping.
        A whole hold uses the head time for the new path/opacity modifiers. */
    public static function applyNoteModifiers(note:Note, strum:FlxSprite, time:Float):Void {
        if (!modifiersActive && note.pythonAngleOffset == 0) return;
        // Remove precisely the rotation applied on the previous frame, even after clear.
        if (note.pythonAngleOffset != 0) {
            note.angle -= note.pythonAngleOffset;
            note.pythonAngleOffset = 0;
        }
        if (!modifiersActive) return;
        var key = (note.mustPress ? "player" : "opponent") + ":" + note.noteData + ":";
        var remaining = (note.isSustainNote && note.sustainParent != null
            ? note.sustainParent.strumTime : note.strumTime) - time;
        var curve = modifiers.get(key + "curve");
        if (curve != null) note.x += ModchartMath.curve(remaining, curve.duration, curve.amount);
        if (!note.isSustainNote) {
            var spin = modifiers.get(key + "spin");
            var angle:Float = spin == null ? 0 : ModchartMath.spin(remaining, spin.duration, spin.amount);
            if (strum != null && modifiers.exists(key + "followAngle")) angle += strum.angle;
            note.pythonAngleOffset = angle;
            note.angle += angle;
        }
        var fade = modifiers.get(key + "fade");
        // Opponent notes that have already hit may carry an alpha from the last frame;
        // don't repeatedly multiply that cached value (the engine removes them below).
        if (fade != null && (note.mustPress || !note.wasGoodHit))
            note.alpha *= ModchartMath.fade(remaining, fade.duration, fade.amount, fade.mode == "hidden");
    }

    public function setVariable(name:String, value:Dynamic):Void {
        if (timingFields.indexOf(name) >= 0) vars.set(name, safe(value));
        else if (name == "babyArrow" && Std.isOfType(value, FlxSprite)) {
            // The generating receptor is available as a temporary property root.
            generatingArrow = cast value;
        }
    }

    var generatingArrow:FlxSprite;

    public function hasFunction(name:String):Bool {
        return !closed && hooks.exists(name) && !failedHooks.exists(name);
    }

    public function load(source:String):Bool {
        if (owner == null || !PythonPaths.allowed(path)) return false;
        var response = PythonRuntime.request({op:"load",id:id,path:path,source:source,
            state:snapshot(),variables:variableObject()}, 3.0);
        workerLoaded = response != null && response.ok == true;
        if (!handle(response,"load")) {
            close();
            return false;
        }
        var names:Array<Dynamic> = cast response.hooks;
        if (names != null) for (name in names) if (Std.isOfType(name,String)) hooks.set(cast name,true);
        Logger.write("DEBUG","Python script loaded","PYTHON " + path,"load");
        return true;
    }

    public function call(name:String, ?args:Array<Dynamic>):Dynamic {
        lastCallOK = true;
        if (!hasFunction(name)) return null;
        // The current receptor must only be available in its actual generation callback.
        if (name != "generateStaticArrows") generatingArrow = null;
        var safeArgs:Array<Dynamic> = args == null ? [] : [for (v in args) safe(v)];
        var response = PythonRuntime.request({op:"call",id:id,hook:name,args:safeArgs,
            state:snapshot(),variables:variableObject()}, name == "update" || name == "updatePost" ? 0.20 : 2.0);
        if (!handle(response,name)) {
            lastCallOK = false;
            failedHooks.set(name,true);
            return null;
        }
        return response.result;
    }

    function handle(response:Dynamic, hook:String):Bool {
        if (response == null) return false;
        if (response.ok != true) {
            Logger.write("ERROR",response.error,"PYTHON " + path,hook);
            return false;
        }
        var commands:Array<Dynamic> = cast response.commands;
        if (commands != null) {
            if (commands.length > 1025) return false;
            for (cmd in commands) {
                try { execute(cast cmd,hook); }
                catch (e:Dynamic) {
                    Logger.write("WARN",Std.string(e),"PYTHON " + path,hook);
                    return false;
                }
            }
        }
        return true;
    }

    function variableObject():Dynamic {
        var obj:Dynamic = {};
        for (key in vars.keys()) Reflect.setField(obj,key,vars.get(key));
        return obj;
    }

    static function finite(n:Float):Float return Math.isFinite(n) ? n : 0;

    static function safe(v:Dynamic):Dynamic {
        if (v == null || Std.isOfType(v,String) || Std.isOfType(v,Bool)) return v;
        if (Std.isOfType(v,Int)) return v;
        if (Std.isOfType(v,Float)) return finite(cast v);
        if (Std.isOfType(v,Note)) {
            var n:Note = cast v;
            return {strumTime:finite(n.strumTime),noteData:n.noteData,noteType:n.noteType,
                mustPress:n.mustPress,isSustainNote:n.isSustainNote,x:n.x,y:n.y};
        }
        // ChartEvent anonymous object, without traversing arbitrary engine fields.
        if (Reflect.isObject(v) && Reflect.hasField(v,"event") && Reflect.hasField(v,"strumtime"))
            return {event:Reflect.field(v,"event"),strumtime:Reflect.field(v,"strumtime"),
                variable1:Reflect.field(v,"variable1"),variable2:Reflect.field(v,"variable2")};
        if (Std.isOfType(v,FlxState)) return {state:Type.getClassName(Type.getClass(v))};
        return null;
    }

    function lane(side:String, index:Int):FlxSprite {
        if (game == null || index < 0 || index >= 4) return null;
        var group = side == "player" ? game.playerStrums : side == "opponent" ? game.dadStrums : null;
        return group != null && index < group.members.length ? group.members[index] : null;
    }

    function camera(root:String):FlxCamera {
        switch (root) {
            case "camGame": return game == null ? FlxG.camera : game.camGame;
            case "camHUD": return game == null ? null : game.camHUD;
            case "camOther": return game == null ? null : game.camOther;
            default: return null;
        }
    }

    function sprite(root:String):FlxSprite {
        if (sprites.exists(root)) return sprites.get(root);
        if (root == "babyArrow") return generatingArrow;
        if (game == null) return null;
        switch (root) {
            case "boyfriend": return game.boyfriend;
            case "dad": return game.dad;
            case "gf": return game.gf;
            default: return Stage.objectMap.get(root);
        }
    }

    function property(path:String):PropertyRef {
        var parts = path.split(".");
        var root = parts.shift();
        var target:Dynamic = null;
        var field:String;
        if (parts.length == 0 && game != null && ["defaultCamZoom","health"].indexOf(root) >= 0)
            return {target:game,field:root};
        if (root == "playerStrums" || root == "opponentStrums") {
            if (parts.length < 2) throw "Invalid lane path " + path;
            var index = Std.parseInt(parts.shift());
            if (index == null) throw "Invalid lane path " + path;
            target = lane(root == "playerStrums" ? "player" : "opponent", index);
            field = parts.join(".");
            if (spriteFields.indexOf(field) < 0) throw "Unsupported strum field " + field;
        } else {
            field = parts.join(".");
            var cam = camera(root);
            if (cam != null) {
                target = cam;
                if (cameraFields.indexOf(field) < 0) throw "Unsupported camera field " + field;
            } else {
                target = sprite(root);
                if (spriteFields.indexOf(field) < 0) throw "Unsupported sprite field " + field;
            }
        }
        if (target == null) return null;
        if (field.indexOf(".") >= 0) {
            var split = field.split(".");
            target = Reflect.getProperty(target,split[0]);
            field = split[1];
        }
        return {target:target,field:field};
    }

    static function snapshotSprite(state:Dynamic, root:String, spr:FlxSprite):Void {
        if (spr == null) return;
        var properties:Array<Dynamic> = [spr.x,spr.y,spr.angle,spr.alpha,spr.visible,spr.flipX,spr.flipY,
            spr.scale.x,spr.scale.y,spr.scrollFactor.x,spr.scrollFactor.y];
        for (i in 0...spriteFields.length) Reflect.setField(state,root+"."+spriteFields[i],safe(properties[i]));
    }

    static function snapshotCamera(state:Dynamic, root:String, cam:FlxCamera):Void {
        if (cam == null) return;
        var properties:Array<Dynamic> = [cam.x,cam.y,cam.angle,cam.alpha,cam.zoom,cam.visible];
        for (i in 0...cameraFields.length) Reflect.setField(state,root+"."+cameraFields[i],safe(properties[i]));
    }

    function snapshot():Dynamic {
        var time = finite(Conductor.songPosition);
        var step:Float = time / Math.max(1,Conductor.stepCrochet);
        if (Conductor.tempoMap != null) step = Conductor.tempoMap.stepAt(time);
        else for (change in Conductor.bpmChangeMap) {
            if (change.songTime <= time) step = change.stepTime + (time - change.songTime) / (15000 / change.bpm);
        }
        var result:Dynamic = {songPosition:time,songBeat:finite(step / 4),bpm:finite(Conductor.bpm),
            crochet:finite(Conductor.crochet),stepCrochet:finite(Conductor.stepCrochet),
            curStep:Math.floor(finite(step)),curBeat:Math.floor(finite(step / 4)),
            screenWidth:FlxG.width,screenHeight:FlxG.height,downScroll:Config.downScroll};
        for (key in vars.keys()) Reflect.setField(result,key,vars.get(key));
        if (game != null) {
            Reflect.setField(result,"curSong",PlayState.SONG == null ? "" : PlayState.SONG.song);
            Reflect.setField(result,"curStage",PlayState.curStage);
            Reflect.setField(result,"isChartSeeking",game.isChartSeeking);
            Reflect.setField(result,"defaultCamZoom",finite(game.defaultCamZoom));
            Reflect.setField(result,"health",finite(game.health));
            var modifierSnapshot=game.modifierManager.snapshot(time);
            for (key in Reflect.fields(modifierSnapshot)) Reflect.setField(result,key,Reflect.field(modifierSnapshot,key));
            for (side in ["player","opponent"]) for (i in 0...4) {
                var strum = lane(side,i);
                if (strum == null) continue;
                var prefix = side + "Strums." + i + ".";
                snapshotSprite(result,side+"Strums."+i,strum);
                var origin = origins.get(strum);
                if (origin != null) {
                    Reflect.setField(result,prefix+"baseX",origin.x);
                    Reflect.setField(result,prefix+"baseY",origin.y);
                    Reflect.setField(result,prefix+"baseAngle",origin.angle);
                    Reflect.setField(result,prefix+"baseAlpha",origin.alpha);
                    Reflect.setField(result,prefix+"baseScaleX",origin.scaleX);
                    Reflect.setField(result,prefix+"baseScaleY",origin.scaleY);
                    Reflect.setField(result,prefix+"baseVisible",origin.visible);
                }
            }
            for (root in ["boyfriend","dad","gf","babyArrow"]) snapshotSprite(result,root,sprite(root));
            for (root in Stage.objectMap.keys()) snapshotSprite(result,root,Stage.objectMap.get(root));
        }
        for (root in ["camGame","camHUD","camOther"]) snapshotCamera(result,root,camera(root));
        for (root in sprites.keys()) snapshotSprite(result,root,sprites.get(root));
        return result;
    }

    static function number(value:Dynamic):Float {
        if (!Std.isOfType(value,Int) && !Std.isOfType(value,Float)) throw "Expected a number";
        var n:Float = cast value;
        if (!Math.isFinite(n)) throw "Non-finite property value";
        return n;
    }

    static function easing(name:String):Float->Float {
        return switch (name.toLowerCase()) {
            case "quadout": FlxEase.quadOut;
            case "quadin": FlxEase.quadIn;
            case "quadinout": FlxEase.quadInOut;
            case "sinein": FlxEase.sineIn;
            case "sineout": FlxEase.sineOut;
            case "sineinout": FlxEase.sineInOut;
            case "cubeinout": FlxEase.cubeInOut;
            case "circout": FlxEase.circOut;
            case "expoout": FlxEase.expoOut;
            case "elasticinout": FlxEase.elasticInOut;
            default: FlxEase.linear;
        };
    }

    function cancelTween(path:String):Void {
        var tween = tweens.get(path);
        if (tween != null && !tween.finished) tween.cancel();
        tweens.remove(path);
    }

    function tweenLaneValue(path:String, target:Dynamic, field:String, value:Float, duration:Float, ease:String):Void {
        cancelTween(path);
        if (duration <= 0) Reflect.setProperty(target,field,value);
        else {
            var fields:Dynamic = {};
            Reflect.setField(fields,field,value);
            tweens.set(path,FlxTween.tween(target,fields,duration,{ease:easing(ease)}));
        }
    }

    function execute(cmd:Array<Dynamic>, hook:String):Void {
        if (cmd == null || cmd.length == 0) return;
        var op:String = Std.string(cmd[0]);
        switch (op) {
            case "set", "tween":
                var path:String = cmd[1];
                var ref = property(path);
                if (ref == null) return; // Characters/receptors may not yet exist during create.
                var old = Reflect.getProperty(ref.target,ref.field);
                var value:Dynamic = Std.isOfType(old,Bool) ? cmd[2] == true : number(cmd[2]);
                if (ref.field == "alpha") value = Math.max(0,Math.min(1,number(value)));
                if (ref.field == "zoom") value = Math.max(0.01,number(value));
                cancelTween(path);
                if (op == "set" || number(cmd[3]) <= 0 || Std.isOfType(old,Bool)) {
                    Reflect.setProperty(ref.target,ref.field,value);
                } else {
                    var fields:Dynamic = {};
                    Reflect.setField(fields,ref.field,value);
                    tweens.set(path,FlxTween.tween(ref.target,fields,number(cmd[3]),{ease:easing(Std.string(cmd[4]))}));
                }
            case "offset", "reset":
                var side:String = cmd[1];
                var index = Std.int(number(cmd[2]));
                var strum = lane(side,index);
                if (strum == null) return;
                var origin = origins.get(strum);
                if (origin == null) return;
                var prefix = side+"Strums."+index+".";
                cancelTween(prefix+"x"); cancelTween(prefix+"y");
                strum.x = origin.x + (op == "offset" ? number(cmd[3]) : 0);
                strum.y = origin.y + (op == "offset" ? number(cmd[4]) : 0);
                if (op == "reset") {
                    cancelTween(prefix+"angle"); cancelTween(prefix+"alpha");
                    cancelTween(prefix+"scale.x"); cancelTween(prefix+"scale.y");
                    strum.angle = origin.angle;
                    strum.alpha = origin.alpha;
                    strum.scale.set(origin.scaleX,origin.scaleY);
                    strum.visible = origin.visible;
                }
            case "tweenOffset", "scale":
                var side:String = cmd[1];
                var index = Std.int(number(cmd[2]));
                var strum = lane(side,index);
                if (strum == null) return;
                var origin = origins.get(strum);
                if (origin == null) return;
                var prefix = side+"Strums."+index+".";
                var duration = Math.max(0,number(cmd[5]));
                var ease = Std.string(cmd[6]);
                if (op == "tweenOffset") {
                    tweenLaneValue(prefix+"x",strum,"x",origin.x+number(cmd[3]),duration,ease);
                    tweenLaneValue(prefix+"y",strum,"y",origin.y+number(cmd[4]),duration,ease);
                } else {
                    tweenLaneValue(prefix+"scale.x",strum.scale,"x",origin.scaleX*Math.max(0.05,Math.min(5,number(cmd[3]))),duration,ease);
                    tweenLaneValue(prefix+"scale.y",strum.scale,"y",origin.scaleY*Math.max(0.05,Math.min(5,number(cmd[4]))),duration,ease);
                }
            case "nativeModifier", "nativeModifierTween":
                if (game==null) return;
                var name=Std.string(cmd[1]);
                var side=Std.string(cmd[3]);
                var index=Std.int(number(cmd[4]));
                var value=number(cmd[2]);
                var duration=op=="nativeModifierTween"?number(cmd[5]):0;
                var ease=op=="nativeModifierTween"?Std.string(cmd[6]):"linear";
                if (!game.modifierManager.tween(name,value,duration,ease,side,index,Conductor.songPosition,id))
                    throw "Invalid modifier: "+name;
            case "nativeModifierClear":
                if (game!=null && !game.modifierManager.clear(Std.string(cmd[1]),Std.int(number(cmd[2])),cmd[3]==null?null:Std.string(cmd[3])))
                    throw "Invalid modifier reset";
            case "curve", "spin", "fade", "followAngle", "clearModifiers":
                if (game == null) return;
                var side:String = cmd[1];
                var index = Std.int(number(cmd[2]));
                if ((side != "player" && side != "opponent") || index < 0 || index >= 4) return;
                var laneKey = side+":"+index;
                var key = laneKey+":"+op;
                switch (op) {
                    case "clearModifiers":
                        for (effect in ["curve","spin","fade","followAngle"]) modifiers.remove(laneKey+":"+effect);
                        waves.remove(laneKey);
                        wavesActive = waves.iterator().hasNext();
                    case "followAngle":
                        if (cmd[3] == true) modifiers.set(key,{ownerId:id,amount:1,duration:1,mode:""});
                        else modifiers.remove(key);
                    case "fade":
                        var mode = Std.string(cmd[3]);
                        if (mode == "off") modifiers.remove(key);
                        else if (mode == "hidden" || mode == "sudden") {
                            var start = Math.max(1,Math.min(10000,number(cmd[4])));
                            var end = Math.max(0,Math.min(start-0.001,number(cmd[5])));
                            modifiers.set(key,{ownerId:id,amount:end,duration:start,mode:mode});
                        }
                    default:
                        var limit = op == "curve" ? 1000 : 10;
                        var amount = Math.max(-limit,Math.min(limit,number(cmd[3])));
                        if (amount == 0) modifiers.remove(key);
                        else modifiers.set(key,{ownerId:id,amount:amount,duration:Math.max(20,Math.min(10000,number(cmd[4]))),mode:""});
                }
                modifiersActive = modifiers.iterator().hasNext();
            case "wave":
                if (game == null) return;
                var side:String = cmd[1];
                var index = Std.int(number(cmd[2]));
                if ((side != "player" && side != "opponent") || index < 0 || index >= 4) return;
                var key = side + ":" + index;
                var amp = Math.max(-1000,Math.min(1000,number(cmd[3])));
                if (amp == 0) waves.remove(key);
                else waves.set(key,{ownerId:id,amplitude:amp,wavelength:Math.max(20,number(cmd[4])),phase:number(cmd[5])});
                wavesActive = waves.iterator().hasNext();
            case "countdown":
                if (game != null && !game.isChartSeeking) game.startCountdown();
            case "video":
                if (game != null && !game.isChartSeeking && !game.startVideo(Std.string(cmd[1]),cast cmd[2]))
                    throw "Could not start video " + Std.string(cmd[1]);
            case "zoom":
                var cg = camera("camGame"); var hud = camera("camHUD");
                if (cg != null) cg.zoom += number(cmd[1]);
                if (hud != null) hud.zoom += number(cmd[2]);
            case "shake":
                if (game != null && game.isChartSeeking) return;
                var cam = camera(Std.string(cmd[1]));
                if (cam != null) cam.shake(number(cmd[2]),number(cmd[3]));
            case "sprite":
                var tag = Std.string(cmd[1]);
                if (!(~/^[A-Za-z_][A-Za-z0-9_]*$/.match(tag)) || tag.length > 48 || sprite(tag) != null
                    || ["camGame","camHUD","camOther","playerStrums","opponentStrums","boyfriend","dad","gf","babyArrow"].indexOf(tag) >= 0)
                    throw "Invalid or duplicate sprite tag " + tag;
                var image = Std.string(cmd[2]);
                if (!AssetCatalog.validRelative(image)) throw "Invalid sprite image path";
                var spr = new FlxSprite(number(cmd[3]),number(cmd[4]));
                try {
                    spr.loadGraphic(Paths.image(image));
                    var cam = camera(Std.string(cmd[5]));
                    if (cam != null) spr.cameras = [cam];
                    owner.add(spr);
                    sprites.set(tag,spr);
                } catch (e:Dynamic) { spr.destroy(); throw e; }
            case "remove":
                removeSprite(Std.string(cmd[1]));
            case "anim":
                var spr = sprite(Std.string(cmd[1]));
                if (Std.isOfType(spr,Character)) (cast spr:Character).playAction(Std.string(cmd[2]),cmd[3] == true);
                else if (spr != null && spr.animation.getByName(Std.string(cmd[2])) != null)
                    spr.animation.play(Std.string(cmd[2]),cmd[3] == true);
            case "noteskin":
                if (game != null) game.changeNoteSkin(Std.string(cmd[1]));
            case "switch":
                if (game != null && game.isChartSeeking) return;
                if (switcher != null) switcher(Std.string(cmd[1]));
                else MenuRouter.switchScriptState(Std.string(cmd[1]));
            case "open_substate":
                if (game != null && game.isChartSeeking) return;
                var path = PythonPaths.custom("substates/"+Std.string(cmd[1]));
                if (path == null) throw "Substate not found: "+Std.string(cmd[1]);
                owner.openSubState(new ModScriptSubstate(path));
            case "close":
                if (Std.isOfType(owner,FlxSubState)) (cast owner:FlxSubState).close();
            case "log":
                var level = Std.string(cmd[1]);
                if (["DEBUG","INFO","SUCCESS","WARN","ERROR"].indexOf(level) < 0) level = "INFO";
                Logger.write(level,Std.string(cmd[2]),"PYTHON " + path,hook);
            default: throw "Unknown Python command " + op;
        }
    }

    function removeSprite(tag:String):Void {
        var spr = sprites.get(tag);
        if (spr == null) return;
        var keys = [for (key in tweens.keys()) if (key.startsWith(tag+".")) key];
        for (key in keys) cancelTween(key);
        owner.remove(spr,true);
        spr.destroy();
        sprites.remove(tag);
    }

    public function close():Void {
        if (closed) return;
        closed = true;
        for (key in [for (key in tweens.keys()) key]) cancelTween(key);
        for (tag in [for (tag in sprites.keys()) tag]) removeSprite(tag);
        // Initial load might have failed before Python was started.
        if (workerLoaded) PythonRuntime.request({op:"drop",id:id});
        workerLoaded = false;
        for (key in [for (key in waves.keys()) if (waves.get(key).ownerId == id) key]) waves.remove(key);
        wavesActive = waves.iterator().hasNext();
        for (key in [for (key in modifiers.keys()) if (modifiers.get(key).ownerId == id) key]) modifiers.remove(key);
        modifiersActive = modifiers.iterator().hasNext();
        if (game!=null) game.modifierManager.clearOwner(id);
        hooks.clear();
        vars.clear();
        owner = null;
        game = null;
    }
}
#end
