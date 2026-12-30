package states.editors.charting;

import system.Section.SwagSection;

/**
 * Editor timing derived from the same section BPM changes as Conductor.
 * Notes and events keep their original millisecond-based JSON representation.
 */
class ChartTimeline
{
    public var starts(default, null):Array<Float> = [];
    public var steps(default, null):Array<Int> = [];
    public var stepLengths(default, null):Array<Float> = [];
    public var count(default, null):Int;
    public var tempo(default, null):system.TempoMap;

    public function new(baseBpm:Float, sections:Array<SwagSection>, ?automation:Array<system.TempoMap.TempoPoint>)
    {
        var bpm = baseBpm > 0 ? baseBpm : 100.0;
        tempo = system.TempoMap.create(automation, baseBpm);
        var time:Float = 0;
        var step:Int = 0;
        count = sections.length;
        for (section in sections)
        {
            if (section.changeBPM && section.bpm > 0) bpm = section.bpm;
            starts.push(time);
            steps.push(step);
            stepLengths.push(15000.0 / (tempo == null ? bpm : tempo.bpmAt(time)));
            var length = section.lengthInSteps > 0 ? section.lengthInSteps : 16;
            step += length;
            time = tempo == null ? time + length * stepLengths[stepLengths.length - 1] : tempo.timeAt(step);
        }
        starts.push(time);
        steps.push(step);
        if (count == 0) stepLengths.push(15000.0 / (tempo == null ? bpm : tempo.bpmAt(time)));
    }

    /** Raw chart lanes 0-3 belong to the section owner; lanes 4-7 to the other side. */
    public static inline function playerLane(lane:Int, mustHit:Bool):Bool {
        return (lane < 4) == mustHit;
    }

    public function start(index:Int):Float
    {
        return starts[Std.int(Math.max(0, Math.min(count, index)))];
    }

    public function end(index:Int):Float
    {
        return start(index + 1);
    }

    public function duration(index:Int):Float
    {
        return end(index) - start(index);
    }

    public function stepMs(index:Int):Float
    {
        return stepLengths[Std.int(Math.max(0, Math.min(stepLengths.length - 1, index)))];
    }

    public function sectionAt(time:Float):Int
    {
        if (count == 0) return 0;
        var lo = 0;
        var hi = count - 1;
        while (lo < hi)
        {
            var mid = (lo + hi + 1) >> 1;
            if (starts[mid] <= time) lo = mid;
            else hi = mid - 1;
        }
        return lo;
    }

    public function stepAt(time:Float):Float
    {
        if (tempo != null) return tempo.stepAt(Math.max(0,time));
        var i = sectionAt(time);
        return steps[i] + (Math.max(0, time) - starts[i]) / stepMs(i);
    }

    public function sectionAtStep(step:Float):Int
    {
        if (count == 0) return 0;
        var lo = 0;
        var hi = count - 1;
        while (lo < hi) {
            var mid = (lo + hi + 1) >> 1;
            if (steps[mid] <= step) lo = mid; else hi = mid - 1;
        }
        return lo;
    }

    public function timeAt(step:Float):Float
    {
        if (tempo != null) return tempo.timeAt(Math.max(0,step));
        if (count == 0) return Math.max(0, step) * stepMs(0);
        var i = sectionAtStep(step);
        return starts[i] + (Math.max(0, step) - steps[i]) * stepMs(i);
    }

    /** division is notes per 4/4 bar: 16 = one step, 24 = sixteenth-note triplets. */
    public function snap(time:Float, division:Int, nearest:Bool = true):Float
    {
        var i = sectionAt(time);
        var spacing = 16.0 / Math.max(1, division);
        var pos = tempo == null ? (Math.max(0, time)-start(i))/(stepMs(i)*spacing) : (stepAt(time)-steps[i])/spacing;
        var tick = nearest ? Math.round(pos) : Math.floor(pos + 0.000001);
        var snapped = tempo == null ? Math.max(0,start(i)+tick*spacing*stepMs(i)) : timeAt(steps[i]+tick*spacing);
        // A section boundary itself is a valid grid point (including odd lengths).
        if (time < end(i)) {
            if (nearest && Math.abs(end(i) - time) < Math.abs(snapped - time))
                return end(i);
            return Math.min(snapped, end(i));
        }
        return snapped;
    }
}
