package system;

import flixel.util.FlxSignal;
import flixel.group.FlxGroup;

typedef CutsceneEvent = {
    time:Float,
    callback:Void->Void,
    order:Int
};

/** A reusable, deterministic timeline. Event order is stable at equal times;
    stopping/restarting inside an event cannot fire the old run's completion. */
class CutsceneManager extends FlxGroup {
    private var events:Array<CutsceneEvent> = [];
    private var elapsedTime:Float = 0;
    private var nextEvent:Int = 0;
    private var runId:Int = 0;

    public var isPlaying:Bool = false;
    public var onStart:FlxSignal = new FlxSignal();
    public var onComplete:FlxSignal = new FlxSignal();

    public function new() {
        super();
    }

    public function addEvent(time:Float, callback:Void->Void):Void {
        if (isPlaying || callback == null || !Math.isFinite(time)) return;
        events.push({time: Math.max(0, time), callback: callback, order: events.length});
        events.sort(function(a, b) {
            var result = Reflect.compare(a.time, b.time);
            return result == 0 ? Reflect.compare(a.order, b.order) : result;
        });
    }

    public function start():Void {
        if (isPlaying) return;
        runId++;
        elapsedTime = 0;
        nextEvent = 0;
        isPlaying = true;
        onStart.dispatch();
    }

    public function cancel():Void {
        runId++;
        isPlaying = false;
    }

    override public function update(elapsed:Float):Void {
        super.update(elapsed);
        if (!isPlaying) return;
        var currentRun = runId;
        if (Math.isFinite(elapsed) && elapsed > 0) elapsedTime += elapsed;
        while (isPlaying && currentRun == runId && nextEvent < events.length && elapsedTime >= events[nextEvent].time) {
            var event = events[nextEvent++];
            try { event.callback(); }
            catch (error:Dynamic) { Logger.error("Cutscene event at " + event.time + "s: " + error); }
        }
        if (isPlaying && currentRun == runId && nextEvent >= events.length) {
            isPlaying = false;
            onComplete.dispatch();
        }
    }

    override public function destroy():Void {
        cancel();
        events = [];
        onStart.removeAll();
        onComplete.removeAll();
        super.destroy();
    }
}
