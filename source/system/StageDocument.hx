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
        return [number(a.length>0 ? a[0] : null,fallback[0]), number(a.length>1 ? a[1] : null,fallback[1])];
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
        if (!object(raw)) throw "Stage must be a JSON object";
        var rawObjects:Dynamic = Reflect.field(raw,"objects");
        if (!Std.isOfType(rawObjects,Array)) throw "Stage requires an objects array";
        var source:Array<Dynamic> = cast rawObjects;
        var result:Array<StageObject> = [];
        for (i in 0...source.length) {
            var v:Dynamic = source[i];
            if (!object(v)) throw "Invalid stage object #" + (i + 1);

            // Never call extension methods on Dynamic JSON members:
            // v.name.trim() becomes a missing method call on hxcpp.
            var name:String = str(Reflect.field(v,"name"),"object");
            if (StringTools.trim(name)=="") name=uniqueName(result,"object");
            var image:String = StringTools.trim(str(Reflect.field(v,"image"),""));
            var position:Array<Float> = pair(Reflect.field(v,"position"),[0,0]);
            var scrollFactor:Float = number(Reflect.field(v,"scrollFactor"),1);
            var scale:Float = clamp(number(Reflect.field(v,"scale"),1),0.01,100);
            Reflect.setField(v,"name",name);
            Reflect.setField(v,"image",image);
            Reflect.setField(v,"position",position);
            Reflect.setField(v,"scrollFactor",scrollFactor);
            Reflect.setField(v,"antialiasing",bool(Reflect.field(v,"antialiasing"),true));
            Reflect.setField(v,"alpha",clamp(number(Reflect.field(v,"alpha"),1),0,1));
            Reflect.setField(v,"layer",number(Reflect.field(v,"layer"),0)==1 ? 1 : 0);
            Reflect.setField(v,"scale",scale);
            normalizeOptionalScale(v,"scaleX",scale);
            normalizeOptionalScale(v,"scaleY",scale);
            normalizeOptionalNumber(v,"scrollFactorX",scrollFactor);
            normalizeOptionalNumber(v,"scrollFactorY",scrollFactor);
            normalizeOptionalNumber(v,"angle",0);
            normalizeOptionalBool(v,"visible",true);
            normalizeOptionalBool(v,"flipX",false);
            normalizeOptionalBool(v,"flipY",false);
            var start:Dynamic = Reflect.field(v,"startAnimation");
            if (start!=null) Reflect.setField(v,"startAnimation",str(start,""));
            var mode:Dynamic = Reflect.field(v,"positionMode");
            if (mode!=null) Reflect.setField(v,"positionMode",str(mode,""));
            var rawAnimations:Dynamic = Reflect.field(v,"animation");
            if (rawAnimations!=null) {
                if (!Std.isOfType(rawAnimations,Array)) throw "Invalid animations on " + name;
                var animations:Array<Dynamic> = cast rawAnimations;
                for (a in animations) {
                    if (!object(a)) throw "Invalid animation on " + name;
                    Reflect.setField(a,"anim",str(Reflect.field(a,"anim"),"idle"));
                    Reflect.setField(a,"name",str(Reflect.field(a,"name"),""));
                    Reflect.setField(a,"fps",Std.int(clamp(number(Reflect.field(a,"fps"),24),1,240)));
                    Reflect.setField(a,"loop",bool(Reflect.field(a,"loop"),true));
                    var indices:Array<Int> = [];
                    var rawIndices:Dynamic = Reflect.field(a,"indices");
                    if (Std.isOfType(rawIndices,Array)) {
                        var values:Array<Dynamic> = cast rawIndices;
                        for (idx in values) {
                            var n = number(idx,-1);
                            if (n >= 0 && n <= 2147483647 && n == Math.floor(n)) indices.push(Std.int(n));
                        }
                    }
                    Reflect.setField(a,"indices",indices);
                }
            }
            result.push(cast v);
        }
        var defaults = blank();
        Reflect.setField(raw,"objects",result);
        Reflect.setField(raw,"defaultCamZoom",clamp(number(Reflect.field(raw,"defaultCamZoom"),defaults.defaultCamZoom),0.05,10));
        Reflect.setField(raw,"bfPosition",pair(Reflect.field(raw,"bfPosition"),defaults.bfPosition));
        Reflect.setField(raw,"gfPosition",pair(Reflect.field(raw,"gfPosition"),defaults.gfPosition));
        Reflect.setField(raw,"dadPosition",pair(Reflect.field(raw,"dadPosition"),defaults.dadPosition));
        var preview:Dynamic = Reflect.field(raw,"previewCharacters");
        if (preview!=null) {
            var ids:Array<Dynamic> = Std.isOfType(preview,Array) ? cast preview : [];
            Reflect.setField(raw,"previewCharacters",[
                str(ids.length>0 ? ids[0] : null,"bf"),
                str(ids.length>1 ? ids[1] : null,"gf"),
                str(ids.length>2 ? ids[2] : null,"dad")
            ]);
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
