package system;

/** Absolute milliseconds; curve/tension describe the interval AFTER this point. */
typedef TempoPoint = {
    var time:Float;
    var bpm:Float;
    var curve:String;
    var ?tension:Float;
    /** "beat" means BPM is shaped in musical progress; omitted = legacy time. */
    var ?domain:String;
}

/** BPM automation integrated against audio time, not an accumulated frame timer. */
class TempoMap {
    public static inline var MIN_BPM:Float = 1;
    public static inline var MAX_BPM:Float = 999;
    public var points(default, null):Array<TempoPoint>;
    var steps:Array<Float> = [];
    var tensions:Array<Float> = [];
    var beatCurves:Array<BeatTempoCurve> = [];

    public static function clean(raw:Dynamic, base:Float):Array<TempoPoint> {
        var result:Array<TempoPoint> = [];
        if (!Std.isOfType(raw, Array)) return result;
        var entries:Array<Dynamic> = cast raw;
        for (entry in entries) {
            if (entry == null || !Reflect.isObject(entry)) continue;
            var t = Std.parseFloat(Std.string(Reflect.field(entry, "time")));
            var bpm = Std.parseFloat(Std.string(Reflect.field(entry, "bpm")));
            if (!Math.isFinite(t) || t < 0 || !Math.isFinite(bpm) || bpm < MIN_BPM || bpm > MAX_BPM) continue;
            var curve = StringTools.trim(Std.string(Reflect.field(entry,"curve"))).toLowerCase();
            curve = switch (curve) {
                case "hold" | "step" | "constant": "hold";
                case "curve" | "custom" | "tension": "curve";
                case "smooth": "smooth";
                default: "linear";
            };
            var rawTension = Std.parseFloat(Std.string(Reflect.field(entry, "tension")));
            var tension = Math.isFinite(rawTension) ? clampTension(rawTension) : 0.0;
            // Keep a saved custom setting when switching between modes.
            var point:TempoPoint = {time:t, bpm:bpm, curve:curve, tension:tension};
            if (Std.string(Reflect.field(entry,"domain")).toLowerCase() == "beat") point.domain = "beat";
            result.push(point);
        }
        result.sort(function(a,b) return a.time < b.time ? -1 : a.time > b.time ? 1 : 0);
        var unique:Array<TempoPoint> = [];
        for (p in result) {
            if (unique.length > 0 && p.time == unique[unique.length - 1].time) unique.pop();
            unique.push(p);
        }
        if (unique.length > 0 && unique[0].time > 0)
            unique.unshift({time:0, bpm:Math.isFinite(base) && base >= MIN_BPM && base <= MAX_BPM ? base : 100, curve:"linear", tension:0});
        return unique;
    }

    public static inline function clampTension(t:Float):Float
        return Math.max(-1, Math.min(1,t));

    /** Safe for old points created by the charting editor and older JSON files. */
    public static function tensionOf(p:TempoPoint):Float {
        var t = Std.parseFloat(Std.string(Reflect.field(p,"tension")));
        return Math.isFinite(t) ? clampTension(t) : 0;
    }

    /** Normalized interpolation (u in [0,1]). Positive tension changes faster
        near the start, negative tension changes faster near the end. */
    static function shape(curve:String, t:Float, u:Float):Float {
        return switch (curve) {
            case "hold": 0.0;
            case "smooth": u*u*(3-2*u);
            case "curve":
                if (t >= 0) {
                    // 1 - (1-u)^4, evaluated without subtraction near u=0.
                    var fast = u*(4+u*(-6+u*(4-u)));
                    u + t*(fast-u);
                } else {
                    var slow = u*u*u*u;
                    u + (-t)*(slow-u);
                }
            default: u;
        }
    }

    /** Exact integral of shape(curve,t,u) from 0 to u. */
    static function shapeIntegral(curve:String, t:Float, u:Float):Float {
        var linear = 0.5*u*u;
        return switch (curve) {
            case "hold": 0.0;
            case "smooth": u*u*u*(1-0.5*u);
            case "curve":
                if (t >= 0) {
                    var fast = u*u*(2+u*(-2+u*(1-0.2*u)));
                    linear + t*(fast-linear);
                } else {
                    var slow = 0.2*u*u*u*u*u;
                    linear + (-t)*(slow-linear);
                }
            default: linear;
        }
    }

    public static inline function isBeatDomain(p:TempoPoint):Bool
        return p != null && p.domain == "beat";

    static function makeBeatCurve(a:TempoPoint,b:TempoPoint):BeatTempoCurve {
        return new BeatTempoCurve(a.bpm,b.bpm,a.curve,tensionOf(a));
    }

    /** Evaluate an individual interval. Hold returns its LEFT limit even at u=1;
        bpmAt() picks the next point at the exact boundary. Used by the graph too. */
    public static function segmentBpm(a:TempoPoint,b:TempoPoint,u:Float):Float {
        if (b == null) return a.bpm;
        u = Math.max(0,Math.min(1,u));
        if (isBeatDomain(a)) return makeBeatCurve(a,b).bpmAtTimeFraction(u);
        return a.bpm + (b.bpm-a.bpm)*shape(a.curve,tensionOf(a),u);
    }

    /** Reuse one curve when drawing multiple samples of an interval. */
    public static function segmentSampler(a:TempoPoint,b:TempoPoint):Float->Float {
        if (b != null && isBeatDomain(a)) {
            var curve = makeBeatCurve(a,b);
            return curve.bpmAtTimeFraction;
        }
        return function(u:Float):Float return segmentBpm(a,b,u);
    }

    /** Integrated BPM in normalized interval time (multiply by interval ms). */
    static inline function area(a:TempoPoint,b:TempoPoint,t:Float,u:Float):Float
        return a.bpm*u + (b.bpm-a.bpm)*shapeIntegral(a.curve,t,u);

    /** Musical length of a tempo segment, in quarter-note beats. */
    public static function segmentBeats(a:TempoPoint,b:TempoPoint):Float {
        if (isBeatDomain(a)) return (b.time-a.time)/(60000.0*makeBeatCurve(a,b).total);
        return (b.time-a.time)*area(a,b,tensionOf(a),1)/60000.0;
    }

    /** Solve the duration of a complete normalized curve for N beats.
        The same integral as the gameplay clock is used for every curve type.
        This does not depend on either endpoint's current timestamp. */
    public static function segmentDurationMs(a:TempoPoint,b:TempoPoint,beats:Float):Float {
        if (!Math.isFinite(beats) || beats < 0) return Math.NaN;
        if (isBeatDomain(a)) return beats*60000.0*makeBeatCurve(a,b).total;
        var meanBpm = area(a,b,tensionOf(a),1);
        if (!Math.isFinite(meanBpm) || meanBpm <= 0)
            return Math.NaN;
        return beats*60000.0/meanBpm;
    }

    /** Null means use the original section-based BPM behavior. */
    public static function create(raw:Dynamic, base:Float):TempoMap {
        var valid = clean(raw, base);
        return valid.length == 0 ? null : new TempoMap(valid);
    }

    /** Exact piecewise-constant clock for charts with explicit meter.
        This does not write automation points into the saved chart. */
    public static function fromSections(base:Float, sections:Array<system.Section.SwagSection>):TempoMap {
        var bpm = Math.isFinite(base) && base > 0 ? base : 100.0;
        var points:Array<TempoPoint> = [{time: 0, bpm: bpm, curve: "hold", tension: 0}];
        var time:Float = 0;
        for (section in sections) {
            if (section.changeBPM && Math.isFinite(section.bpm) && section.bpm > 0 && section.bpm != bpm) {
                bpm = section.bpm;
                var point:TempoPoint = {time: time, bpm: bpm, curve: "hold", tension: 0};
                if (time == 0) points[0] = point;
                else points.push(point);
            }
            time += system.TimeSignature.sectionLength(section) * 15000.0 / bpm;
        }
        return new TempoMap(points);
    }

    function new(valid:Array<TempoPoint>) {
        points = valid;
        for (p in points) tensions.push(tensionOf(p));
        steps.push(0);
        for (i in 1...points.length) {
            var a = points[i-1];
            var b = points[i];
            var curve = isBeatDomain(a) ? makeBeatCurve(a,b) : null;
            beatCurves.push(curve);
            var meanBpm = curve == null ? area(a,b,tensions[i-1],1) : 1/curve.total;
            steps.push(steps[i-1] + (b.time-a.time)*meanBpm/15000.0);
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

    public function bpmAt(time:Float):Float {
        if (time <= 0) return points[0].bpm;
        var i = index(time,true);
        var a = points[i];
        if (i+1 >= points.length || a.curve == "hold") return a.bpm;
        var b = points[i+1];
        var u = Math.min(1,(time-a.time)/(b.time-a.time));
        var curve = beatCurves[i];
        if (curve != null) return curve.bpmAtTimeFraction(u);
        return a.bpm + (b.bpm-a.bpm)*shape(a.curve,tensions[i],u);
    }

    public function stepAt(time:Float):Float {
        if (time <= 0) return time*points[0].bpm/15000.0;
        var i = index(time,true);
        var a = points[i];
        var dt = time-a.time;
        if (i+1 >= points.length || a.curve == "hold")
            return steps[i] + a.bpm*dt/15000.0;
        var b = points[i+1];
        var span = b.time-a.time;
        var curve = beatCurves[i];
        if (curve != null)
            return steps[i] + (steps[i+1]-steps[i])*curve.beatFraction(dt/span);
        return steps[i] + area(a,b,tensions[i],Math.min(1,dt/span))*span/15000.0;
    }

    public function timeAt(step:Float):Float {
        if (step <= 0) return step*15000.0/points[0].bpm;
        var i = index(step,false);
        var a = points[i];
        var stepArea = (step-steps[i])*15000.0;
        if (i+1 >= points.length || a.curve == "hold" || stepArea == 0)
            return a.time + stepArea/a.bpm;

        var b = points[i+1];
        var span = b.time-a.time;
        var curve = beatCurves[i];
        if (curve != null)
            return a.time + span*curve.timeFraction((step-steps[i])/(steps[i+1]-steps[i]));
        var target = stepArea/span;
        var delta = b.bpm-a.bpm;
        var tension:Float = tensions[i];
        if (delta == 0) return a.time + stepArea/a.bpm;
        if (a.curve == "linear" || (a.curve == "curve" && tension == 0)) {
            // Stable analytic quadratic inverse for linear ramps.
            var u = 2*target/(a.bpm+Math.sqrt(Math.max(0,a.bpm*a.bpm+2*delta*target)));
            return a.time + span*Math.max(0,Math.min(1,u));
        }

        // All supported BPM curves are positive and monotone in accumulated
        // steps. Use safeguarded Newton iterations with a bisection fallback
        // to invert the exact integral, not a sampled approximation.
        var lo:Float = 0;
        var hi:Float = 1;
        var u = Math.max(0,Math.min(1,target/area(a,b,tension,1)));
        for (iteration in 0...56) {
            var error = area(a,b,tension,u)-target;
            if (Math.abs(error) <= 1e-12) break;
            if (error > 0) hi = u; else lo = u;
            if (hi-lo <= 1e-14) { u = (lo+hi)*0.5; break; }
            var derivative = a.bpm + delta*shape(a.curve,tension,u);
            var candidate = u-error/derivative;
            if (candidate <= lo || candidate >= hi || !Math.isFinite(candidate))
                candidate = (lo+hi)*0.5;
            if (candidate == u) break;
            u = candidate;
        }
        return a.time + span*u;
    }
}
