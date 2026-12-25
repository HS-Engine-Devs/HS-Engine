package game;

/** Per-session callbacks for authored note types. An explicit true replaces
    the default directional animation, without changing judgment or receptors. */
class NoteBehaviorRegistry<T> {
    var handlers:Map<String, T->Bool> = new Map();

    public function new() {}

    static function key(type:String, phase:String):String {
        if (type == null || phase == null) return null;
        var id = StringTools.trim(type).toLowerCase();
        var action = StringTools.trim(phase).toLowerCase();
        if (id == "" || (action != "playerhit" && action != "opponenthit" && action != "miss")) return null;
        return action + ":" + id;
    }

    public function register(type:String, phase:String, handler:T->Bool):Bool {
        var id = key(type, phase);
        if (id == null || handler == null) return false;
        handlers.set(id, handler);
        return true;
    }

    public function run(type:String, phase:String, value:T):Bool {
        var id = key(type, phase);
        if (id == null) return false;
        var handler = handlers.get(id);
        return handler != null && handler(value);
    }

    public function clear():Void {
        handlers = new Map();
    }
}
