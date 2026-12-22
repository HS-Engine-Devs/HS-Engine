package states.editors.charting;

/** Decoded, time-indexed amplitude envelope. No dependency on Flixel or playback. */
class ChartWaveformEnvelope {
    public var sampleRate(default, null):Int;
    public var channels(default, null):Int;
    public var framesPerBin(default, null):Int;
    public var totalFrames(default, null):Int = 0;
    public var peaks(default, null):Array<Float> = [];
    public var rms(default, null):Array<Float> = [];
    public var maxPeak(default, null):Float = 0;
    public var durationMs(get, never):Float;

    var binFrames:Int = 0;
    var binPeak:Float = 0;
    var binEnergy:Float = 0;

    public function new(sampleRate:Int, channels:Int) {
        this.sampleRate = sampleRate;
        this.channels = channels;
        // 5 ms time bins give good detail when zoomed while keeping memory small.
        framesPerBin = Std.int(Math.max(1, Math.round(sampleRate * 0.005)));
    }

    inline function get_durationMs():Float return totalFrames * 1000.0 / sampleRate;

    /** Little-endian integer PCM: unsigned 8-bit and signed 16/24/32-bit.
        Vorbis always enters through the signed 16-bit path. */
    public static inline function pcm(getByte:Int->Int, offset:Int, bits:Int):Float {
        return switch (bits) {
            case 8: (getByte(offset) - 128) / 128.0;
            case 16:
                var raw = getByte(offset) | (getByte(offset + 1) << 8);
                (raw >= 32768 ? raw - 65536 : raw) / 32768.0;
            case 24:
                var raw = getByte(offset) | (getByte(offset + 1) << 8) | (getByte(offset + 2) << 16);
                (raw >= 8388608 ? raw - 16777216 : raw) / 8388608.0;
            case 32:
                var raw = getByte(offset) | (getByte(offset + 1) << 8)
                    | (getByte(offset + 2) << 16) | (getByte(offset + 3) << 24);
                raw / 2147483648.0;
            default: 0;
        };
    }

    public function addPCM(getByte:Int->Int, offset:Int, frames:Int, bits:Int):Void {
        var sampleBytes = bits >> 3;
        var index = offset;
        for (frame in 0...frames) {
            for (channel in 0...channels) {
                var value = pcm(getByte, index, bits);
                binPeak = Math.max(binPeak, Math.abs(value));
                binEnergy += value * value;
                index += sampleBytes;
            }
            binFrames++;
            totalFrames++;
            if (binFrames == framesPerBin) commit();
        }
    }

    function commit():Void {
        if (binFrames == 0) return;
        peaks.push(binPeak);
        rms.push(Math.sqrt(binEnergy / (binFrames * channels)));
        maxPeak = Math.max(maxPeak, binPeak);
        binPeak = binEnergy = 0;
        binFrames = 0;
    }

    public function finish():Void commit();

    /** Read actual peak and RMS over a chart pixel's time interval. */
    public function range(startMs:Float, endMs:Float):{peak:Float, rms:Float} {
        if (endMs <= 0 || startMs >= durationMs || peaks.length == 0) return {peak:0, rms:0};
        var binMs = framesPerBin * 1000.0 / sampleRate;
        var first = Std.int(Math.max(0, Math.floor(startMs / binMs)));
        var last = Std.int(Math.min(peaks.length, Math.max(first + 1, Math.ceil(endMs / binMs))));
        var peak:Float = 0;
        var energy:Float = 0;
        for (i in first...last) {
            peak = Math.max(peak, peaks[i]);
            energy += rms[i] * rms[i];
        }
        // Limited normalization makes quieter tracks visible without turning silence into sound.
        var gain = maxPeak > 0 ? Math.min(4, 1 / maxPeak) : 1;
        return {peak:Math.min(1, peak * gain),
            rms:Math.min(1, Math.sqrt(energy / Math.max(1, last - first)) * gain)};
    }
}
