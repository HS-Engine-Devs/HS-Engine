package states.editors.charting;

import haxe.io.Bytes;

/** PCM timeline of a supplied percussion cue, with sample-accurate onsets.
    Most notes are a native byte copy; only overlapping portions need mixing. */
class ChartClickMix
{
    static inline var HEADER:Int = 44;
    static inline var MAX_BYTES:Int = 64 * 1024 * 1024;
    public var wav(default, null):Bytes;
    public var done(get, never):Bool;
    var sample:Bytes;
    var rate:Int;
    var times:Array<Float>;
    var totalFrames:Int;
    var cursor:Int = 0;
    var lastFrame:Int = -1;
    var writtenEnd:Int = 0;

    public function new(sample:Bytes, rate:Int, duration:Float, times:Array<Float>) {
        if (sample == null || sample.length < 2 || rate < 8000 || rate > 96000
            || !Math.isFinite(duration) || duration <= 0) throw "Invalid hitsound PCM";
        var frames:Float = duration * rate / 1000.0;
        if (!Math.isFinite(frames) || frames * 2.0 + HEADER + 2 > MAX_BYTES)
            throw "Hitsound track exceeds 64 MiB";
        totalFrames = Math.ceil(frames);
        this.sample = sample;
        this.rate = rate;
        this.times = times;
        wav = Bytes.alloc(HEADER + totalFrames * 2);
        // Little-endian PCM WAV. Always mono, signed 16-bit.
        text(0, "RIFF"); put32(4, wav.length - 8); text(8, "WAVE");
        text(12, "fmt "); put32(16, 16); put16(20, 1); put16(22, 1);
        put32(24, rate); put32(28, rate * 2); put16(32, 2); put16(34, 16);
        text(36, "data"); put32(40, totalFrames * 2);
    }

    inline function get_done():Bool return cursor >= times.length;

    function text(at:Int, value:String):Void {
        for (i in 0...value.length) wav.set(at + i, StringTools.fastCodeAt(value, i));
    }

    inline function put16(at:Int, value:Int):Void {
        wav.set(at, value & 255); wav.set(at + 1, (value >> 8) & 255);
    }

    inline function put32(at:Int, value:Int):Void {
        put16(at, value & 65535); put16(at + 2, value >>> 16);
    }

    public static inline function read16(data:Bytes, at:Int):Int {
        var value = data.get(at) | (data.get(at + 1) << 8);
        return value >= 32768 ? value - 65536 : value;
    }

    public function pump(maxNotes:Int):Void {
        var requestEnd = Std.int(Math.min(times.length, cursor + maxNotes));
        while (cursor < requestEnd) {
            var time = times[cursor++];
            if (!Math.isFinite(time) || time < 0) continue;
            var frame = Math.round(time * rate / 1000.0);
            if (frame >= totalFrames || frame == lastFrame) continue;
            lastFrame = frame;
            var count = Std.int(Math.min(sample.length >> 1, totalFrames - frame));
            if (count <= 0) continue;
            var overlap = Std.int(Math.max(0, Math.min(count, writtenEnd - frame)));
            var to = HEADER + frame * 2;
            for (i in 0...overlap) {
                var outAt = to + i * 2;
                var mixed = read16(wav, outAt) + read16(sample, i * 2);
                put16(outAt, Std.int(Math.max(-32768, Math.min(32767, mixed))));
            }
            if (count > overlap)
                wav.blit(to + overlap * 2, sample, overlap * 2, (count - overlap) * 2);
            writtenEnd = Std.int(Math.max(writtenEnd, frame + count));
        }
    }
}
