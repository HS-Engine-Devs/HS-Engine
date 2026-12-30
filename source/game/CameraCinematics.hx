package game;

import system.EventDuration;
using StringTools;

/** A chart-authored visual layer; it never edits the underlying camera targets.
    All tracks are sampled on the song clock, so a chart seek needs no timers. */
typedef CinematicFrame = {
    var x:Float;
    var y:Float;
    var gameZoom:Float;
    var hudZoom:Float;
    var gameRoll:Float;
    var hudRoll:Float;
}

private class CameraChannel {
    var initial:Float;
    var destination:Float;
    var start:Float = 0;
    var duration:Float = 0;
    var ease:String = "linear";

    public function new(value:Float = 0) {
        initial = destination = value;
    }

    public inline function at(time:Float):Float {
        return duration <= 0 ? destination : initial + (destination-initial) *
            ModifierManager.easeValue(ease,(time-start)/duration);
    }

    public function to(value:Float,time:Float,ms:Float,easing:String):Void {
        initial = at(time);
        destination = value;
        start = time;
        duration = ms;
        ease = easing;
    }

    /** A transient effect starts at the accent and decays back to zero. */
    public function pulse(value:Float,time:Float,ms:Float,easing:String):Void {
        initial = value;
        destination = 0;
        start = time;
        duration = ms;
        ease = easing;
    }
}

class CameraCinematics {
    public static final eventNames:Array<String> = [
        "camera offset", "camera zoom", "camera roll",
        "camera pulse", "camera sway", "camera reset"
    ];
    public var used(default,null):Bool = false;

    var offsetX = new CameraChannel();
    var offsetY = new CameraChannel();
    var gameZoom = new CameraChannel(1);
    var hudZoom = new CameraChannel(1);
    var gameRoll = new CameraChannel();
    var hudRoll = new CameraChannel();
    var pulseGame = new CameraChannel();
    var pulseHud = new CameraChannel();
    var pulseRoll = new CameraChannel();

    var swayX = new CameraChannel();
    var swayY = new CameraChannel();
    var swayRoll = new CameraChannel();
    var swayStart:Float = 0;
    var swayEnd:Float = 0;
    var swayPeriod:Float = 1000;
    var swayGain = new CameraChannel();
    var frame:CinematicFrame = {x:0,y:0,gameZoom:1,hudZoom:1,gameRoll:0,hudRoll:0};

    public function new() {}

    public static function handles(kind:String):Bool {
        return kind != null && eventNames.indexOf(kind) >= 0;
    }

    static function numeric(text:String):Float {
        if (text == null) return Math.NaN;
        text = text.trim();
        if (!(~/^[-+]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)$/.match(text))) return Math.NaN;
        return Std.parseFloat(text);
    }

    static function values(text:String,defaults:Array<Float>):Array<Float> {
        var items = text == null ? [] : text.split(";");
        if (items.length > defaults.length) return null;
        var result:Array<Float> = [];
        for (i in 0...defaults.length) {
            var value = i < items.length && items[i].trim() != "" ? numeric(items[i]) : defaults[i];
            if (!Math.isFinite(value)) return null;
            result.push(value);
        }
        return result;
    }

    static inline function clamp(value:Float,min:Float,max:Float):Float {
        return Math.max(min,Math.min(max,value));
    }

    static function timing(text:String,beatMs:Float,defaultDuration:String,defaultEase:String):{ms:Float,ease:String} {
        var parts = text == null ? [] : text.split(";");
        if (parts.length > 2) return null;
        var duration = parts.length > 0 && parts[0].trim() != "" ? parts[0] : defaultDuration;
        var ms = EventDuration.seconds(duration,beatMs)*1000;
        if (!Math.isFinite(ms) || ms < 0 || ms > 600000) return null;
        var ease = parts.length > 1 && parts[1].trim() != "" ? parts[1].trim() : defaultEase;
        return {ms:ms,ease:ease};
    }

    /** Validate the entire event before mutating its tracks. Durations use
        the same seconds/ms/beats convention as the existing chart events. */
    public function event(kind:String,v1:String,v2:String,time:Float,beatMs:Float):Bool {
        if (!handles(kind) || !Math.isFinite(time) || !Math.isFinite(beatMs) || beatMs <= 0) return false;
        switch (kind) {
            case "camera offset", "camera zoom", "camera roll":
                var a = kind == "camera offset" ? offsetX : kind == "camera zoom" ? gameZoom : gameRoll;
                var b = kind == "camera offset" ? offsetY : kind == "camera zoom" ? hudZoom : hudRoll;
                var v = values(v1,[a.at(time),b.at(time)]);
                var t = timing(v2,beatMs,"1b","sineInOut");
                if (v == null || t == null || v1 == null || v1.trim() == "") return false;
                switch (kind) {
                    case "camera offset":
                        v[0] = clamp(v[0],-2000,2000); v[1] = clamp(v[1],-2000,2000);
                    case "camera zoom":
                        v[0] = clamp(v[0],0.3,2.5); v[1] = clamp(v[1],0.5,1.8);
                    default:
                        v[0] = clamp(v[0],-45,45); v[1] = clamp(v[1],-30,30);
                }
                var specified = v1.split(";");
                if (specified[0].trim() != "") a.to(v[0],time,t.ms,t.ease);
                if (specified.length > 1 && specified[1].trim() != "") b.to(v[1],time,t.ms,t.ease);

            case "camera pulse":
                var v = values(v1,[Math.NaN,0,0]);
                var t = timing(v2,beatMs,"0.5b","quadOut");
                if (v == null || t == null || t.ms <= 0) return false;
                pulseGame.pulse(clamp(v[0],-0.4,0.65),time,t.ms,t.ease);
                pulseHud.pulse(clamp(v[1],-0.3,0.4),time,t.ms,t.ease);
                pulseRoll.pulse(clamp(v[2],-20,20),time,t.ms,t.ease);

            case "camera sway":
                var v = values(v1,[Math.NaN,0,0]);
                var parts = v2 == null ? [] : v2.split(";");
                if (v == null || parts.length > 2) return false;
                var period = EventDuration.seconds(parts.length > 0 && parts[0].trim() != "" ? parts[0] : "2b",beatMs)*1000;
                var length = EventDuration.seconds(parts.length > 1 && parts[1].trim() != "" ? parts[1] : "8b",beatMs)*1000;
                if (!Math.isFinite(period) || !Math.isFinite(length) || period < 100 || length <= 0 || length > 600000) return false;
                swayStart = time; swayEnd = time+length; swayPeriod = period;
                swayGain.to(1,time,0,"linear");
                swayX.to(clamp(v[0],-250,250),time,0,"linear");
                swayY.to(clamp(v[1],-180,180),time,0,"linear");
                swayRoll.to(clamp(v[2],-25,25),time,0,"linear");

            case "camera reset":
                var t = timing((v1 == null ? "" : v1)+";"+(v2 == null ? "" : v2),beatMs,"1b","sineInOut");
                if (t == null) return false;
                offsetX.to(0,time,t.ms,t.ease); offsetY.to(0,time,t.ms,t.ease);
                gameZoom.to(1,time,t.ms,t.ease); hudZoom.to(1,time,t.ms,t.ease);
                gameRoll.to(0,time,t.ms,t.ease); hudRoll.to(0,time,t.ms,t.ease);
                pulseGame.to(0,time,t.ms,t.ease); pulseHud.to(0,time,t.ms,t.ease); pulseRoll.to(0,time,t.ms,t.ease);
                swayGain.to(0,time,t.ms,t.ease);
            default: return false;
        }
        used = true;
        return true;
    }

    /** Reuses a result object; only called once per gameplay frame. */
    public function sample(time:Float):CinematicFrame {
        frame.x = offsetX.at(time);
        frame.y = offsetY.at(time);
        frame.gameZoom = clamp(gameZoom.at(time)*(1+pulseGame.at(time)),0.2,3);
        frame.hudZoom = clamp(hudZoom.at(time)*(1+pulseHud.at(time)),0.35,2.2);
        frame.gameRoll = gameRoll.at(time)+pulseRoll.at(time);
        frame.hudRoll = hudRoll.at(time);
        if (time >= swayStart && time < swayEnd) {
            var elapsed = time-swayStart;
            var ramp = Math.max(1,Math.min(swayPeriod*0.5,(swayEnd-swayStart)*0.25));
            var envelope = ModifierManager.easeValue("sineInOut",Math.min(elapsed,swayEnd-time)/ramp);
            envelope *= swayGain.at(time);
            var phase = elapsed/swayPeriod*Math.PI*2;
            frame.x += Math.sin(phase)*swayX.at(time)*envelope;
            frame.y += Math.sin(phase+Math.PI/2)*swayY.at(time)*envelope;
            frame.gameRoll += Math.sin(phase)*swayRoll.at(time)*envelope;
        }
        frame.gameRoll = clamp(frame.gameRoll,-55,55);
        return frame;
    }
}
