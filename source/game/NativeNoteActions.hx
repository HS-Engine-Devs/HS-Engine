package game;

/** An engine-native note action. All fields are normalized before gameplay. */
typedef NativeNoteAction = {
    var player:Array<String>;
    var opponent:Array<String>;
    var gf:Array<String>;
    var front:String;
    var lock:Bool;
    var repeatOnSustain:Bool;
    var suppressDefault:Bool;
    var shake:Float;
    var shakeDuration:Float;
    var sound:String;
    var soundLibrary:String;
    var volume:Float;
}

class NativeNoteActions {
    var rules:Map<String, NativeNoteAction> = new Map();
    var next:Map<String, Int> = new Map();

    public function new() {}

    static function key(type:String, phase:String):String {
        if (type == null || phase == null) return null;
        var id = StringTools.trim(type).toLowerCase();
        var action = StringTools.trim(phase).toLowerCase();
        if (id == "" || (action != "playerhit" && action != "opponenthit" && action != "miss")) return null;
        return action + ":" + id;
    }

    static function object(value:Dynamic):Bool {
        return value != null && Reflect.isObject(value) && !Std.isOfType(value, Array) && !Std.isOfType(value, String);
    }

    static function string(value:Dynamic):String {
        return Std.isOfType(value, String) ? StringTools.trim(cast value) : "";
    }

    static function names(value:Dynamic):Array<String> {
        var result:Array<String> = [];
        if (Std.isOfType(value, String)) {
            var name = string(value);
            if (name != "") result.push(name);
        } else if (Std.isOfType(value, Array)) {
            var values:Array<Dynamic> = cast value;
            for (item in values) {
                var name = string(item);
                if (name != "") result.push(name);
            }
        }
        return result;
    }

    static function flag(data:Dynamic, field:String, fallback:Bool):Bool {
        var value:Dynamic = Reflect.field(data, field);
        return Std.isOfType(value, Bool) ? (cast value : Bool) : fallback;
    }

    static function number(data:Dynamic, field:String, fallback:Float, min:Float, max:Float):Float {
        var value:Dynamic = Reflect.field(data, field);
        if (!Std.isOfType(value, Float) && !Std.isOfType(value, Int)) return fallback;
        var n:Float = Std.parseFloat(Std.string(value));
        return Math.isFinite(n) ? Math.min(max, Math.max(min, n)) : fallback;
    }

    public function setRule(type:String, phase:String, data:Dynamic):Bool {
        var id = key(type, phase);
        if (id == null || !object(data)) return false;
        var player = names(Reflect.field(data, "player"));
        var opponent = names(Reflect.field(data, "opponent"));
        var gf = names(Reflect.field(data, "gf"));
        var front = string(Reflect.field(data, "front")).toLowerCase();
        var ownAnimation = phase.toLowerCase() == "opponenthit" ? opponent.length > 0 : player.length > 0;
        var sound = string(Reflect.field(data, "sound"));
        var library = string(Reflect.field(data, "soundLibrary"));
        // Accept local asset IDs, never URLs, absolute paths or traversal.
        var assetId = ~/^[A-Za-z0-9_][A-Za-z0-9_\-\/]*$/;
        if (!assetId.match(sound) || sound.indexOf("//") >= 0 || StringTools.endsWith(sound, "/")) sound = "";
        var libraryId = ~/^[A-Za-z0-9_\-]+$/;
        if (!libraryId.match(library)) library = "";
        rules.set(id, {
            player: player, opponent: opponent, gf: gf,
            front: front == "bf" || front == "dad" ? front : "",
            lock: flag(data, "lock", true),
            repeatOnSustain: flag(data, "repeatOnSustain", false),
            suppressDefault: flag(data, "suppressDefault", ownAnimation),
            shake: number(data, "shake", 0, 0, 0.05),
            shakeDuration: number(data, "shakeDuration", 0.12, 0, 5),
            sound: sound, soundLibrary: library,
            volume: number(data, "volume", 1, 0, 1)
        });
        return true;
    }

    public function get(type:String, phase:String):NativeNoteAction {
        var id = key(type, phase);
        return id == null ? null : rules.get(id);
    }

    public function all():Iterator<NativeNoteAction> return rules.iterator();

    /** Cycle author-supplied variations independently for each type/phase/actor. */
    public function nextAnimation(type:String, phase:String, actor:String, names:Array<String>):String {
        if (names == null || names.length == 0) return null;
        if (names.length == 1) return names[0];
        var id = key(type, phase);
        if (id == null) return names[0];
        id += ":" + actor;
        var previous:Null<Int> = next.get(id);
        var index:Int = previous == null ? 0 : previous;
        index = index % names.length;
        next.set(id, (index + 1) % names.length);
        return names[index];
    }
}
