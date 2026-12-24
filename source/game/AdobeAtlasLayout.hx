package game;

/** Reading the Adobe metadata is cheap; geometry is estimated from the union
    of transformed sprite instances instead of allocating flattened frames. */
typedef AdobeBounds = {
    var left:Float;
    var top:Float;
    var right:Float;
    var bottom:Float;
}

typedef AdobeLabelRange = {
    var start:Int;
    var end:Int; // exclusive
}

class AdobeAtlasLayout {
    public var root(default, null):Dynamic;
    public var symbols(default, null):Map<String, Dynamic> = new Map();
    var sizes:Map<String, AdobeBounds> = new Map();
    var cached:Map<String, AdobeBounds> = new Map();
    var visiting:Map<String, Bool> = new Map();

    public function new(document:Dynamic, maps:Array<Dynamic>) {
        root = field(document, ["AN", "ANIMATION", "animation"]);
        var dict:Dynamic = field(document, ["SD", "SYMBOL_DICTIONARY", "symbolDictionary"]);
        for (symbol in array(field(dict, ["S", "Symbols", "symbols", "SYMBOLS"]))) {
            var name = field(symbol, ["SN", "SYMBOL_name", "name", "symbolName"]);
            if (name != null) symbols.set(Std.string(name), symbol);
        }
        for (map in maps) {
            var atlas = field(map, ["ATLAS", "atlas"]);
            for (record in array(field(atlas, ["SPRITES", "sprites"]))) {
                var sprite = field(record, ["SPRITE", "sprite"]);
                if (sprite == null) sprite = record;
                var name = field(sprite, ["name", "N"]);
                var w = number(field(sprite, ["w", "width"]), 0);
                var h = number(field(sprite, ["h", "height"]), 0);
                if (field(sprite, ["rotated"]) == true) { var old = w; w = h; h = old; }
                if (name != null && w > 0 && h > 0)
                    sizes.set(Std.string(name), {left:0, top:0, right:w, bottom:h});
            }
        }
    }

    /** Adobe spritemap JSON may begin with a UTF-8 BOM. */
    public static function stripBom(text:String):String {
        if (text == null) return null;
        var bom = "\uFEFF";
        return StringTools.startsWith(text, bom) ? text.substr(bom.length) : text;
    }

    /** Read named ranges independently on each layer. Empty marker layers
        declare their explicit spans in DU, and may deliberately overlap.
        On a drawing layer, a label is a start marker for the next label. */
    public static function labelRanges(symbol:Dynamic, limit:Int):Map<String, AdobeLabelRange> {
        var result:Map<String, AdobeLabelRange> = new Map();
        for (layer in layers(symbol)) {
            var frames = array(field(layer, ["FR", "FRAMES", "frames"]));
            var markersOnly = true;
            var layerEnd = 0;
            var labels:Array<{name:String, start:Int, duration:Int}> = [];
            for (frame in frames) {
                var start = Std.int(number(field(frame, ["I", "index"]), 0));
                var duration = Std.int(Math.max(1, number(field(frame, ["DU", "duration"]), 1)));
                layerEnd = Std.int(Math.max(layerEnd, start + duration));
                if (array(field(frame, ["E", "ELEMENTS", "elements"])).length > 0) markersOnly = false;
                var name = field(frame, ["N", "name", "label", "LABEL"]);
                if (name != null && Std.string(name) != "" && start >= 0 && start < limit)
                    labels.push({name:Std.string(name), start:start, duration:duration});
            }
            labels.sort(function(a,b) return a.start - b.start);
            for (i in 0...labels.length) {
                var label = labels[i];
                var end = markersOnly ? label.start + label.duration : layerEnd;
                if (!markersOnly) {
                    for (j in (i + 1)...labels.length) if (labels[j].start > label.start) {
                        end = labels[j].start;
                        break;
                    }
                }
                end = Std.int(Math.min(limit, end));
                if (end > label.start && !result.exists(label.name))
                    result.set(label.name, {start:label.start, end:end});
            }
        }
        return result;
    }

    public static function field(object:Dynamic, names:Array<String>):Dynamic {
        if (object == null) return null;
        for (name in names) if (Reflect.hasField(object, name)) return Reflect.field(object, name);
        return null;
    }

    public static function array(value:Dynamic):Array<Dynamic> {
        return Std.isOfType(value, Array) ? cast value : [];
    }

    static function number(value:Dynamic, fallback:Float):Float {
        if (value == null) return fallback;
        var n = Std.parseFloat(Std.string(value));
        return Math.isFinite(n) ? n : fallback;
    }

    static function layers(symbol:Dynamic):Array<Dynamic> {
        return array(field(field(symbol, ["TL", "TIMELINE", "timeline"]), ["L", "LAYERS", "layers"]));
    }

    public static function timelineLength(symbol:Dynamic):Int {
        var length = 0;
        for (layer in layers(symbol)) for (frame in array(field(layer, ["FR", "FRAMES", "frames"]))) {
            var start = Std.int(number(field(frame, ["I", "index"]), 0));
            var duration = Std.int(Math.max(1, number(field(frame, ["DU", "duration"]), 1)));
            length = Std.int(Math.max(length, start + duration));
        }
        return length;
    }

    public static function merge(a:AdobeBounds, b:AdobeBounds):AdobeBounds {
        if (a == null) return b;
        if (b == null) return a;
        return {left:Math.min(a.left,b.left), top:Math.min(a.top,b.top),
            right:Math.max(a.right,b.right), bottom:Math.max(a.bottom,b.bottom)};
    }

    static function transformed(bounds:AdobeBounds, instance:Dynamic):AdobeBounds {
        if (bounds == null) return null;
        var matrix = array(field(instance, ["M3D", "Matrix3D", "matrix3D", "M", "matrix"]));
        var a:Float = 1; var b:Float = 0; var c:Float = 0;
        var d:Float = 1; var tx:Float = 0; var ty:Float = 0;
        if (matrix.length >= 16) {
            a=number(matrix[0],1); b=number(matrix[1],0); c=number(matrix[4],0);
            d=number(matrix[5],1); tx=number(matrix[12],0); ty=number(matrix[13],0);
        } else if (matrix.length >= 6) {
            a=number(matrix[0],1); b=number(matrix[1],0); c=number(matrix[2],0);
            d=number(matrix[3],1); tx=number(matrix[4],0); ty=number(matrix[5],0);
        }
        var result:AdobeBounds = null;
        for (x in [bounds.left,bounds.right]) for (y in [bounds.top,bounds.bottom]) {
            var px = a*x+c*y+tx;
            var py = b*x+d*y+ty;
            result = merge(result, {left:px,top:py,right:px,bottom:py});
        }
        return result;
    }

    public function symbolBounds(name:String):AdobeBounds {
        if (cached.exists(name)) return cached.get(name);
        if (!symbols.exists(name) || visiting.exists(name)) return null;
        visiting.set(name,true);
        var bounds = timelineBounds(symbols.get(name));
        visiting.remove(name);
        cached.set(name,bounds);
        return bounds;
    }

    public function timelineBounds(symbol:Dynamic):AdobeBounds {
        var bounds:AdobeBounds = null;
        for (layer in layers(symbol)) for (frame in array(field(layer, ["FR", "FRAMES", "frames"])))
            for (element in array(field(frame, ["E", "ELEMENTS", "elements"]))) {
                var sprite = field(element, ["ASI", "ATLAS_SPRITE_instance", "atlasSpriteInstance"]);
                var nested = field(element, ["SI", "SYMBOL_Instance", "symbolInstance"]);
                if (sprite != null) {
                    var name = field(sprite, ["N", "name"]);
                    if (name != null) bounds = merge(bounds, transformed(sizes.get(Std.string(name)), sprite));
                } else if (nested != null) {
                    var name = field(nested, ["SN", "SYMBOL_name", "symbolName", "name"]);
                    if (name != null) bounds = merge(bounds, transformed(symbolBounds(Std.string(name)), nested));
                }
            }
        return bounds;
    }
}
