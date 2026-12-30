package system;

/** Absolute milliseconds; curve describes the segment AFTER this point. */
typedef TempoPoint = {
    var time:Float;
    var bpm:Float;
    var curve:String;
}

/** BPM automation integrated against audio time, not an accumulated frame timer. */
class TempoMap {
    public static inline var MIN_BPM:Float = 1;
    public static inline var MAX_BPM:Float = 999;
    public var points(default, null):Array<TempoPoint>;
    var steps:Array<Float> = [];

    public static function clean(raw:Dynamic, base:Float):Array<TempoPoint> {
        var result:Array<TempoPoint> = [];
        if (!Std.isOfType(raw, Array)) return result;
        var entries:Array<Dynamic> = cast raw;
        for (entry in entries) {
            if (entry == null || !Reflect.isObject(entry)) continue;
            var t = Std.parseFloat(Std.string(Reflect.field(entry, "time")));
            var bpm = Std.parseFloat(Std.string(Reflect.field(entry, "bpm")));
            if (!Math.isFinite(t) || t < 0 || !Math.isFinite(bpm) || bpm < MIN_BPM || bpm > MAX_BPM) continue;
            result.push({time:t, bpm:bpm, curve:Reflect.field(entry,"curve") == "hold" ? "hold" : "linear"});
        }
        result.sort(function(a,b) return a.time < b.time ? -1 : a.time > b.time ? 1 : 0);
        var unique:Array<TempoPoint> = [];
        for (p in result) {
            if (unique.length > 0 && p.time == unique[unique.length - 1].time) unique.pop();
            unique.push(p);
        }
        if (unique.length > 0 && unique[0].time > 0)
            unique.unshift({time:0, bpm:Math.isFinite(base) && base >= MIN_BPM && base <= MAX_BPM ? base : 100, curve:"linear"});
        return unique;
    }

    /** Null means use the original section-based BPM behavior. */
    public static function create(raw:Dynamic, base:Float):TempoMap {
        var valid = clean(raw, base);
        return valid.length == 0 ? null : new TempoMap(valid);
    }

    function new(valid:Array<TempoPoint>) {
        points = valid;
        steps.push(0);
        for (i in 1...points.length) {
            var a = points[i-1];
            var b = points[i];
            var average = a.curve == "hold" ? a.bpm : (a.bpm+b.bpm)*0.5;
            steps.push(steps[i-1] + (b.time-a.time)*average/15000.0);
        }
    }

    function index(value:Float, byTime:Bool):Int {
        var lo = 0;
        var hi = points.length - 1;
        while (lo < hi) {
            var mid = (lo + hi + 1) >> 1;
            if ((byTime ? points[mid].time : steps[mid]) <= value) lo = mid;
            else hi = mid-1;
        }
        return lo;
    }

    function slope(i:Int):Float {
        var a = points[i];
        if (a.curve == "hold" || i+1 >= points.length) return 0;
        var b = points[i+1];
        return (b.bpm-a.bpm)/(b.time-a.time);
    }

    public function bpmAt(time:Float):Float {
        if (time <= 0) return points[0].bpm;
        var i = index(time,true);
        return points[i].bpm + slope(i)*(time-points[i].time);
    }

    public function stepAt(time:Float):Float {
        if (time <= 0) return time*points[0].bpm/15000.0;
        var i = index(time,true);
        var dt = time-points[i].time;
        return steps[i] + (points[i].bpm+0.5*slope(i)*dt)*dt/15000.0;
    }

    public function timeAt(step:Float):Float {
        if (step <= 0) return step*15000.0/points[0].bpm;
        var i = index(step,false);
        var a = points[i];
        var area = (step-steps[i])*15000.0;
        // Stable quadratic inverse, including near-zero slopes and deceleration.
        return a.time + 2*area/(a.bpm + Math.sqrt(Math.max(0,a.bpm*a.bpm+2*slope(i)*area)));
    }
}
