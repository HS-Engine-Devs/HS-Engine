package game;

/** Song-local, platform-independent modifier rack. Values are sampled by song time,
    never wall time. One rack per lane; no Python calls or allocations per note. */
class ModifierManager {
    public static final names:Array<String> = ["drunk","tipsy","tornado","wave","reverse","split","alternate","cross","flip","invert","boost","brake","stealth","hidden","sudden","blink","mini","perspective","bumpy","beat","spin","confusion","speed","x","y","angle","alpha","scale"];
    var racks:Array<Map<String,ModifierValue>> = [for (i in 0...8) new Map<String,ModifierValue>()];
    var frames:Array<ModifierLane> = [for (i in 0...8) new ModifierLane(i % 4)];
    public var used(default,null):Bool = false;
    public var active(default,null):Bool = false;
    public var minimumSpeed(default,null):Float = 1;

    public function new() {}

    public static function normalize(name:String):String {
        if (name == null) return "";
        return switch (StringTools.trim(name).toLowerCase()) {
            case "scrollspeed", "scroll speed": "speed";
            case "rotation": "angle";
            default: StringTools.trim(name).toLowerCase();
        };
    }
    public static inline function defaultValue(name:String):Float return name == "speed" || name == "scale" || name == "alpha" ? 1 : 0;
    public static function validSide(side:String):Bool return side == "player" || side == "opponent" || side == "both";
    public static function validLane(lane:Int):Bool return lane >= -1 && lane < 4;
    public static function limit(name:String, value:Float):Float {
        if (!Math.isFinite(value)) return defaultValue(name);
        return switch (name) {
            case "speed": Math.max(0.25,Math.min(4,value));
            case "scale": Math.max(0.1,Math.min(3,value));
            case "x", "y": Math.max(-2000,Math.min(2000,value));
            case "angle": Math.max(-3600,Math.min(3600,value));
            case "drunk", "tipsy", "tornado", "wave", "bumpy", "beat", "spin", "confusion": Math.max(-2,Math.min(2,value));
            default: Math.max(0,Math.min(1,value));
        };
    }
    static inline function matches(index:Int, side:String, lane:Int):Bool {
        return (side == "both" || (index < 4 ? side == "player" : side == "opponent")) && (lane == -1 || index % 4 == lane);
    }
    public static function easeValue(name:String, t:Float):Float {
        t = ModchartMath.unit(t);
        return switch (name == null ? "linear" : name.toLowerCase()) {
            case "quadin": t*t;
            case "quadout": t*(2-t);
            case "quadinout": t < 0.5 ? 2*t*t : 1-2*(1-t)*(1-t);
            case "sinein": 1-Math.cos(t*Math.PI/2);
            case "sineout": Math.sin(t*Math.PI/2);
            case "sineinout": (1-Math.cos(t*Math.PI))/2;
            case "cubein": t*t*t;
            case "cubeout": 1-(1-t)*(1-t)*(1-t);
            case "cubeinout": t < 0.5 ? 4*t*t*t : 1-4*(1-t)*(1-t)*(1-t);
            case "expoout": t >= 1 ? 1 : 1-Math.pow(2,-10*t);
            case "circout": Math.sqrt(1-(1-t)*(1-t));
            default: t;
        };
    }
    public function get(name:String, side:String, lane:Int, time:Float):Float {
        name = normalize(name);
        if (lane < 0 || lane > 3 || (side != "player" && side != "opponent")) return defaultValue(name);
        return sample(racks[(side == "player" ? 0 : 4)+lane],name,time);
    }
    static inline function sample(rack:Map<String,ModifierValue>, name:String, time:Float):Float {
        var entry = rack.get(name);
        if (entry == null) return defaultValue(name);
        return entry.at(time);
    }
    public function set(name:String, value:Float, side:String, lane:Int, time:Float, owner:Int=0):Bool
        return tween(name,value,0,"linear",side,lane,time,owner);
    public function tween(name:String, value:Float, duration:Float, easing:String, side:String, lane:Int, time:Float, owner:Int=0):Bool {
        name = normalize(name);
        if (names.indexOf(name) < 0 || !validSide(side) || !validLane(lane) || !Math.isFinite(value) || !Math.isFinite(duration) || !Math.isFinite(time)) return false;
        value = limit(name,value);
        duration = Math.max(0,Math.min(duration,600))*1000;
        for (i in 0...8) if (matches(i,side,lane)) {
            var rack = racks[i];
            var startValue = sample(rack,name,time);
            if (duration == 0 && value == defaultValue(name)) rack.remove(name);
            else if (startValue != value || value != defaultValue(name)) rack.set(name,new ModifierValue(startValue,value,time,duration,easing,owner));
            else rack.remove(name);
        }
        if (value != defaultValue(name)) used = true;
        return true;
    }
    public function clear(side:String="both", lane:Int=-1, ?name:String):Bool {
        if (!validSide(side) || !validLane(lane)) return false;
        var only = normalize(name);
        if (only != "" && names.indexOf(only) < 0) return false;
        for (i in 0...8) if (matches(i,side,lane)) {
            if (only == "") racks[i].clear(); else racks[i].remove(only);
        }
        return true;
    }
    public function clearOwner(owner:Int):Void {
        for (rack in racks) for (key in [for (key in rack.keys()) if (rack.get(key).owner == owner) key]) rack.remove(key);
    }
    public inline function lane(player:Bool,index:Int):ModifierLane return frames[(player ? 0 : 4)+index];

    /** Sample all eight lanes once per gameplay frame. No state persists across songs. */
    public function update(time:Float, beat:Float, down:Bool, height:Float, spacing:Float):Void {
        active = false;
        minimumSpeed = 1;
        for (i in 0...8) {
            var m = racks[i];
            var f = frames[i];
            f.reset();
            for (name in m.keys()) {
                var entry = m.get(name);
                var value = entry.at(time);
                if (Math.abs(value-defaultValue(name)) > 0.000001) {
                    f.set(name,value);
                    active = true;
                }
            }
            f.finish(beat,down,height,spacing);
            minimumSpeed = Math.min(minimumSpeed,f.speed);
        }
    }
    /** Sparse snapshots: defaults are resolved by the bridge. */
    public function snapshot(time:Float):Dynamic {
        var out:Dynamic = {};
        if (!used) return out;
        for (i in 0...8) for (key in racks[i].keys()) {
            var value = racks[i].get(key).at(time);
            if (value != defaultValue(key)) Reflect.setField(out,"modifier."+(i<4?"player":"opponent")+"."+(i%4)+"."+key,value);
        }
        return out;
    }
}

private class ModifierValue {
    public var owner:Int;
    var startValue:Float;
    var target:Float;
    var start:Float;
    var duration:Float;
    var easing:String;
    public function new(startValue:Float,target:Float,start:Float,duration:Float,easing:String,owner:Int) {
        this.startValue=startValue; this.target=target; this.start=start; this.duration=duration; this.easing=easing; this.owner=owner;
    }
    public inline function at(time:Float):Float return duration <= 0 ? target : startValue+(target-startValue)*ModifierManager.easeValue(easing,(time-start)/duration);
}
