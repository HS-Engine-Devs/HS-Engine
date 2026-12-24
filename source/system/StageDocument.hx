package system;

import haxe.Json;
using StringTools;

typedef StageAnimation = {
    var anim:String;
    var name:String;
    var fps:Int;
    var loop:Bool;
    var indices:Array<Int>;
}

typedef StageObject = {
    var name:String;
    var position:Array<Float>;
    var image:String;
    var scrollFactor:Float;
    var antialiasing:Bool;
    var alpha:Float;
    var layer:Int;
    var scale:Float;
    var ?animation:Array<StageAnimation>;
    var ?scaleX:Null<Float>;
    var ?scaleY:Null<Float>;
    var ?scrollFactorX:Null<Float>;
    var ?scrollFactorY:Null<Float>;
    var ?angle:Null<Float>;
    var ?flipX:Null<Bool>;
    var ?flipY:Null<Bool>;
    var ?visible:Null<Bool>;
    var ?startAnimation:String;
    var ?positionMode:String;
}

typedef StageData = {
    var objects:Array<StageObject>;
    var defaultCamZoom:Float;
    var bfPosition:Array<Float>;
    var gfPosition:Array<Float>;
    var dadPosition:Array<Float>;
    // Identifiers used only by the editor; SONG still controls the actual cast.
    var ?previewCharacters:Array<String>;
}

/** JSON contract shared by the editor and PlayState. Unknown fields are retained. */
class StageDocument {
    public static function blank():StageData {
        return {objects:[], defaultCamZoom:0.9, bfPosition:[770,100],
            gfPosition:[400,130], dadPosition:[100,100]};
    }

    public static function newObject(name:String, image:String):StageObject {
        return {name:name, image:image, position:[0,0], scrollFactor:1,
            antialiasing:true, alpha:1, layer:0, scale:1, positionMode:"topLeft"};
    }

    public static function number(value:Dynamic, fallback:Float):Float {
        if (value == null || (!Std.isOfType(value, Float) && !Std.isOfType(value, Int))) return fallback;
        var n:Float = value;
        return Math.isFinite(n) ? n : fallback;
    }

    public static function clamp(value:Float, low:Float, high:Float):Float {
        return Math.max(low, Math.min(high, value));
    }

    static function str(value:Dynamic, fallback:String):String {
        return Std.isOfType(value, String) ? cast value : fallback;
    }

    static function bool(value:Dynamic, fallback:Bool):Bool {
        return Std.isOfType(value, Bool) ? cast value : fallback;
    }

    static function pair(value:Dynamic, fallback:Array<Float>):Array<Float> {
        if (!Std.isOfType(value, Array)) return fallback.copy();
        var a:Array<Dynamic> = cast value;
        return [number(a[0],fallback[0]), number(a[1],fallback[1])];
    }

    static function object(value:Dynamic):Bool {
        return value != null && Reflect.isObject(value) && !Std.isOfType(value, Array)
            && !Std.isOfType(value, String);
    }

    public static function uniqueName(objects:Array<StageObject>, base:String, except:Int = -1):String {
        base = base.trim();
        if (base == "") base = "object";
        var candidate = base;
        var i = 2;
        while (true) {
            var taken = false;
            for (j in 0...objects.length)
                if (j != except && objects[j].name == candidate) {taken = true; break;}
            if (!taken) return candidate;
            candidate = base + "_" + i++;
        }
        return candidate;
    }

    // JSON fields must stay Dynamic while checking their presence. hxcpp can
    // otherwise specialize a dynamic member to Float/Bool from its assignment.
    static function normalizeOptionalNumber(target:Dynamic, key:String, fallback:Float):Void {
        var value:Dynamic = Reflect.field(target,key);
        if (value != null) Reflect.setField(target,key,number(value,fallback));
    }

    static function normalizeOptionalScale(target:Dynamic, key:String, fallback:Float):Void {
        var value:Dynamic = Reflect.field(target,key);
        if (value != null) Reflect.setField(target,key,clamp(number(value,fallback),0.01,100));
    }

    static function normalizeOptionalBool(target:Dynamic, key:String, fallback:Bool):Void {
        var value:Dynamic = Reflect.field(target,key);
        if (value != null) Reflect.setField(target,key,bool(value,fallback));
    }

    public static function parse(text:String):StageData {
        if (text == null) throw "Missing stage JSON";
        if (text.charCodeAt(0) == 0xFEFF) text = text.substr(1);
        var raw:Dynamic = Json.parse(text);
        if (!object(raw) || !Std.isOfType(raw.objects, Array)) throw "Stage requires an objects array";
        var source:Array<Dynamic> = cast raw.objects;
        var result:Array<StageObject> = [];
        for (i in 0...source.length) {
            var v:Dynamic = source[i];
            if (!object(v)) throw "Invalid stage object #" + (i + 1);
            // Retain names so existing getObject(name) scripts keep working.
            v.name = str(v.name,"object");
            if (v.name.trim()=="") v.name=uniqueName(result,"object");
            v.image = str(v.image,"").trim();
            v.position = pair(v.position,[0,0]);
            v.scrollFactor = number(v.scrollFactor,1);
            v.antialiasing = bool(v.antialiasing,true);
            v.alpha = clamp(number(v.alpha,1),0,1);
            v.layer = number(v.layer,0) == 1 ? 1 : 0;
            v.scale = clamp(number(v.scale,1),0.01,100);
            normalizeOptionalScale(v,"scaleX",v.scale);
            normalizeOptionalScale(v,"scaleY",v.scale);
            normalizeOptionalNumber(v,"scrollFactorX",v.scrollFactor);
            normalizeOptionalNumber(v,"scrollFactorY",v.scrollFactor);
            normalizeOptionalNumber(v,"angle",0);
            normalizeOptionalBool(v,"visible",true);
            normalizeOptionalBool(v,"flipX",false);
            normalizeOptionalBool(v,"flipY",false);
            if (v.startAnimation != null) v.startAnimation = str(v.startAnimation,"");
            if (v.animation != null) {
                if (!Std.isOfType(v.animation, Array)) throw "Invalid animations on " + v.name;
                var animations:Array<Dynamic> = cast v.animation;
                for (a in animations) {
                    if (!object(a)) throw "Invalid animation on " + v.name;
                    a.anim = str(a.anim,"idle");
                    a.name = str(a.name,"");
                    a.fps = Std.int(clamp(number(a.fps,24),1,240));
                    a.loop = bool(a.loop,true);
                    var indices:Array<Int> = [];
                    if (Std.isOfType(a.indices, Array)) {
                        var values:Array<Dynamic> = cast a.indices;
                        for (idx in values) {
                            var n = number(idx,-1);
                            if (n >= 0 && n <= 2147483647 && n == Math.floor(n)) indices.push(Std.int(n));
                        }
                    }
                    a.indices = indices;
                }
            }
            result.push(cast v);
        }
        var defaults = blank();
        raw.objects = result;
        raw.defaultCamZoom = clamp(number(raw.defaultCamZoom,defaults.defaultCamZoom),0.05,10);
        raw.bfPosition = pair(raw.bfPosition,defaults.bfPosition);
        raw.gfPosition = pair(raw.gfPosition,defaults.gfPosition);
        raw.dadPosition = pair(raw.dadPosition,defaults.dadPosition);
        if (raw.previewCharacters != null) {
            var ids:Array<Dynamic> = Std.isOfType(raw.previewCharacters,Array) ? cast raw.previewCharacters : [];
            raw.previewCharacters = [str(ids[0],"bf"),str(ids[1],"gf"),str(ids[2],"dad")];
        }
        return cast raw;
    }

    public static function stringify(data:StageData, pretty:Bool = false):String {
        return Json.stringify(data,null,pretty ? "\t" : null);
    }

    public static function rolePosition(data:StageData, role:Int):Array<Float> {
        return role == 0 ? data.bfPosition : role == 1 ? data.gfPosition : data.dadPosition;
    }
}
