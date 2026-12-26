package system;

/** One local video request owns one continuation, even on skip + EOF races.
    Video backend callbacks report a result; the state consumes it on update. */
class CutsceneSession {
    public var name(default, null):String;
    public var reason(default, null):String;
    var continuation:Void->Void;
    var consumed:Bool = false;

    public function new(name:String, continuation:Void->Void) {
        this.name = name;
        this.continuation = continuation;
    }

    public function requestFinish(reason:String):Bool {
        if (consumed || this.reason != null) return false;
        this.reason = reason == null ? "completed" : reason;
        return true;
    }

    public function takeContinuation():Void->Void {
        if (consumed || reason == null) return null;
        consumed = true;
        var callback = continuation;
        continuation = null;
        return callback;
    }

    public function cancel():Void {
        consumed = true;
        continuation = null;
        if (reason == null) reason = "cancelled";
    }
}
