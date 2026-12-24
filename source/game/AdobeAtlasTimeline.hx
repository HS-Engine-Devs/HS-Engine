package game;

/** Flatten existing Adobe drawing instances into lightweight 2D transforms.
    No bitmap is created for a pose and the same sheet is reused by every limb. */
typedef AdobeAffine = {
    var a:Float; var b:Float; var c:Float; var d:Float;
    var tx:Float; var ty:Float;
}
typedef AdobeLimb = {
    var sprite:String;
    var matrix:AdobeAffine;
}

class AdobeAtlasTimeline {
    var layout:AdobeAtlasLayout;
    var lengths:Map<String, Int> = new Map();

    public function new(layout:AdobeAtlasLayout) {
        this.layout = layout;
        for (name in layout.symbols.keys())
            lengths.set(name, AdobeAtlasLayout.timelineLength(layout.symbols.get(name)));
    }

    static inline function get(o:Dynamic, names:Array<String>):Dynamic
        return AdobeAtlasLayout.field(o, names);

    static inline function array(o:Dynamic):Array<Dynamic>
        return AdobeAtlasLayout.array(o);

    public static function number(value:Dynamic, fallback:Float):Float {
        if (value == null) return fallback;
        var n = Std.parseFloat(Std.string(value));
        return Math.isFinite(n) ? n : fallback;
    }

    public static function identity():AdobeAffine
        return {a:1,b:0,c:0,d:1,tx:0,ty:0};

    public static function instanceMatrix(instance:Dynamic):AdobeAffine {
        var m = array(get(instance, ["M3D","Matrix3D","matrix3D","M","matrix"]));
        if (m.length >= 16) return {a:number(m[0],1),b:number(m[1],0),c:number(m[4],0),
            d:number(m[5],1),tx:number(m[12],0),ty:number(m[13],0)};
        if (m.length >= 6) return {a:number(m[0],1),b:number(m[1],0),c:number(m[2],0),
            d:number(m[3],1),tx:number(m[4],0),ty:number(m[5],0)};
        return identity();
    }

    /** parent * child, using Adobe/Flash's 2D affine convention. */
    public static function compose(parent:AdobeAffine, child:AdobeAffine):AdobeAffine {
        return {
            a:parent.a*child.a+parent.c*child.b, b:parent.b*child.a+parent.d*child.b,
            c:parent.a*child.c+parent.c*child.d, d:parent.b*child.c+parent.d*child.d,
            tx:parent.a*child.tx+parent.c*child.ty+parent.tx,
            ty:parent.b*child.tx+parent.d*child.ty+parent.ty
        };
    }

    public function pose(symbol:String, frame:Int):Array<AdobeLimb> {
        var out:Array<AdobeLimb> = [];
        var timeline = symbol == "" ? layout.root : layout.symbols.get(symbol);
        if (timeline != null) walk(timeline, frame, identity(), out, new Map<String,Bool>(), 0);
        return out;
    }

    function walk(symbol:Dynamic, frame:Int, parent:AdobeAffine, out:Array<AdobeLimb>,
        stack:Map<String,Bool>, depth:Int):Void {
        if (depth >= 48 || out.length >= 4096) throw "Adobe atlas exceeds nesting/limb limit";
        var layers = array(get(get(symbol,["TL","TIMELINE","timeline"]),["L","LAYERS","layers"]));
        // Adobe lists the uppermost layer first; paint from the bottom up.
        var i = layers.length;
        while (i > 0) {
            var layer = layers[--i];
            for (record in array(get(layer,["FR","FRAMES","frames"]))) {
                var start = Std.int(number(get(record,["I","index"]),0));
                var duration = Std.int(Math.max(1,number(get(record,["DU","duration"]),1)));
                if (frame < start || frame >= start+duration) continue;
                for (element in array(get(record,["E","ELEMENTS","elements"]))) {
                    var sprite = get(element,["ASI","ATLAS_SPRITE_instance","atlasSpriteInstance"]);
                    var nested = get(element,["SI","SYMBOL_Instance","symbolInstance"]);
                    if (sprite != null) {
                        var name = get(sprite,["N","name"]);
                        if (name != null) out.push({sprite:Std.string(name),matrix:compose(parent,instanceMatrix(sprite))});
                    } else if (nested != null) {
                        var name = Std.string(get(nested,["SN","SYMBOL_name","symbolName","name"]));
                        if (!layout.symbols.exists(name) || stack.exists(name)) continue;
                        var length = lengths.get(name);
                        if (length == null || length <= 0) continue;
                        var first = Std.int(number(get(nested,["FF","firstFrame"]),0));
                        var loop = Std.string(get(nested,["LP","loop"])).toUpperCase();
                        var child = first + frame - start;
                        if (loop == "SF" || loop == "SINGLE FRAME" || loop == "SINGLEFRAME") child = first;
                        else if (loop == "PO" || loop == "PLAY ONCE" || loop == "PLAYONCE")
                            child = Std.int(Math.max(0,Math.min(length-1,child)));
                        else child = ((child % length) + length) % length;
                        child = Std.int(Math.max(0,Math.min(length-1,child)));
                        stack.set(name,true);
                        walk(layout.symbols.get(name),child,compose(parent,instanceMatrix(nested)),out,stack,depth+1);
                        stack.remove(name);
                    }
                }
                break;
            }
        }
    }
}
