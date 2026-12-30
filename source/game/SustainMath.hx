package game;

/** Shared sustain timing and scroll geometry for gameplay and chart practice. */
class SustainMath {
    public static function count(length:Float, stepMs:Float):Int {
        if (!Math.isFinite(length) || !Math.isFinite(stepMs) || length <= 0 || stepMs <= 0) return 0;
        // Preserve the last partial step (e.g. 1/32 snap). Tolerance prevents
        // a phantom extra segment on an exact step at a fractional BPM.
        return Std.int(Math.max(1, Math.ceil(length / stepMs - 0.0000001)));
    }

    public static inline function time(head:Float, index:Int, stepMs:Float, length:Float):Float
        return head + (index >= count(length, stepMs) ? length : index * stepMs);

    /** One tick per musical step, with an exact final partial tick. */
    public static function segmentTimes(head:Float, length:Float, stepMs:Float, ?tempo:system.TempoMap):Array<Float> {
        var result:Array<Float> = [];
        if (!Math.isFinite(head) || !Math.isFinite(length) || length <= 0) return result;
        if (tempo == null) {
            for (i in 0...count(length, stepMs)) result.push(time(head, i+1, stepMs, length));
        } else {
            var start = tempo.stepAt(head);
            var end = tempo.stepAt(head+length);
            var total = Std.int(Math.max(1,Math.ceil(end-start-0.0000001)));
            for (i in 1...(total+1)) result.push(i == total ? head+length : tempo.timeAt(start+i));
        }
        return result;
    }

    public static function noteY(strumY:Float, position:Float, time:Float, speed:Float,
        down:Bool, sustain:Bool, end:Bool, bpm:Float, pixel:Bool, swagWidth:Float):Float {
        var y = strumY + (down ? 1 : -1) * 0.45 * (position - time) * speed;
        if (down && sustain) {
            var crochet = 60000.0 / bpm;
            if (end) {
                y += 10.5 * (crochet / 400) * 1.5 * speed + 46 * (speed - 1);
                y -= 46 * (1 - crochet / 600) * speed;
                if (pixel) y += 8;
            }
            y += swagWidth / 2 - 60.5 * (speed - 1);
            y += 27.5 * (bpm / 100 - 1) * (speed - 1) + 19;
        }
        return y;
    }
}
