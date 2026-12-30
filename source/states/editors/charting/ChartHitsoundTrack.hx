package states.editors.charting;

import haxe.io.Bytes;
import haxe.io.BytesBuffer;
import lime.media.AudioBuffer;
import openfl.media.Sound;
import flixel.FlxG;
import flixel.system.FlxSound;
#if (sys && !flash)
import lime.media.vorbis.VorbisFile;
import lime.utils.Assets as LimeAssets;
import lime.utils.Bytes as LimeBytes;
#end

/** Native click track, not a series of per-frame play() calls. The chart's
    absolute millisecond timestamps become offsets in a single PCM buffer. */
class ChartHitsoundTrack
{
    public var available(default, null):Bool = false;
    public var ready(get, never):Bool;
    var sample:Bytes;
    var rate:Int = 44100;
    var times:Array<Float> = [];
    var duration:Float = 0;
    var buildAfter:Float = 0;
    var dirty:Bool = false;
    var mix:ChartClickMix;
    var buffer:AudioBuffer;
    var sound:Sound;
    var voice:FlxSound;
    var lastSync:Float = -100;
    var driftFrames:Int = 0;
    var playbackFailed:Bool = false;

    public function new(asset:String) {
        #if (sys && !flash)
        try {
            decode(asset);
            available = sample != null && sample.length > 0;
        } catch (e:Dynamic) {
            Logger.warn("Chart hitsound: PCM unavailable, using tick fallback: " + e);
        }
        #end
    }

    inline function get_ready():Bool return sound != null && !playbackFailed;

    #if (sys && !flash)
    function decode(asset:String):Void {
        var decoder:VorbisFile = null;
        try {
            var bytes:LimeBytes = null;
            try { bytes = LimeAssets.getBytes(asset); } catch (_:Dynamic) {}
            if (bytes != null && bytes.length > 0) decoder = VorbisFile.fromBytes(bytes);
            if (decoder == null) {
                var path:String = null;
                try { path = LimeAssets.getPath(asset); } catch (_:Dynamic) {}
                if (path == null || !sys.FileSystem.exists(path)) {
                    var colon = asset.indexOf(":");
                    path = colon < 0 ? asset : asset.substr(colon + 1);
                }
                decoder = VorbisFile.fromFile(path);
            }
            if (decoder == null) throw "Cannot open OGG cue";
            var info = decoder.info();
            if (info == null || info.rate < 8000 || info.rate > 96000
                || info.channels < 1 || info.channels > 2) throw "Invalid cue format";
            rate = info.rate;
            var channels = info.channels;
            var scratch = LimeBytes.alloc(16384);
            var output = new BytesBuffer();
            var frames = 0;
            while (frames < rate * 2) {
                var got = decoder.read(scratch, 0, scratch.length, false, 2, true);
                if (got < 0) throw "Cue decode failed";
                if (got == 0) break;
                if (got % (channels * 2) != 0) throw "Incomplete cue frame";
                var count = Std.int(got / (channels * 2));
                if (channels == 1) output.addBytes(scratch, 0, got);
                else for (i in 0...count) {
                    var a = ChartClickMix.read16(scratch, i * 4);
                    var b = ChartClickMix.read16(scratch, i * 4 + 2);
                    var value = Std.int((a + b) / 2);
                    output.addByte(value & 255);
                    output.addByte((value >> 8) & 255);
                }
                frames += count;
            }
            if (frames == 0 || frames >= rate * 2) throw "Cue must be shorter than two seconds";
            sample = output.getBytes();
            decoder.clear();
        } catch (e:Dynamic) {
            if (decoder != null) {
                try { decoder.clear(); } catch (_:Dynamic) {}
            }
            throw e;
        }
    }
    #end

    /** Selection/UI rebuilds do not invalidate the track. Only time edits or a
        different audio length require a new buffer. Input is sorted & deduped. */
    public function setNotes(next:Array<Float>, length:Float):Void {
        if (!available || !Math.isFinite(length) || length <= 0) return;
        var same = Math.abs(duration - length) < 0.1 && next.length == times.length;
        if (same) for (i in 0...next.length) if (next[i] != times[i]) { same = false; break; }
        if (same) return;
        var first = times.length == 0;
        release();
        playbackFailed = false;
        times = next;
        duration = length;
        dirty = next.length > 0;
        // First enable starts immediately; rapid edits coalesce for 100 ms.
        buildAfter = haxe.Timer.stamp() + (first ? 0.0 : 0.10);
    }

    /** Mix incrementally on the main thread (small chunks, no per-note SFX
        objects). Native APIs are only called on the main thread. */
    public function pump():Void {
        #if (sys && !flash)
        if (!available || !dirty || haxe.Timer.stamp() < buildAfter) return;
        try {
            if (mix == null) mix = new ChartClickMix(sample, rate, duration, times);
            var until = haxe.Timer.stamp() + 0.003;
            do { mix.pump(64); } while (!mix.done && haxe.Timer.stamp() < until);
            if (!mix.done) return;
            buffer = AudioBuffer.fromBytes(mix.wav);
            if (buffer == null) throw "Cannot decode generated PCM";
            sound = Sound.fromAudioBuffer(buffer);
            if (sound == null) throw "Cannot create audio track";
            dirty = false;
            mix = null;
        } catch (e:Dynamic) {
            dirty = false;
            playbackFailed = true;
            release();
            Logger.warn("Chart hitsound: click track unavailable, using tick fallback: " + e);
        }
        #end
    }

    /** Synchronize at start/seek; compensate only sustained large drift
        afterwards, rather than restarting on ordinary audio-clock jitter. */
    public function sync(time:Float, limit:Float):Bool {
        if (!ready) return false;
        if (time >= limit || time >= duration) {
            stop();
            return true;
        }
        try {
            var now = haxe.Timer.stamp();
            if (voice != null) {
                if (!voice.playing || Math.abs(voice.time - time) > 65) driftFrames++;
                else driftFrames = 0;
                if (driftFrames >= 3 && now - lastSync > 0.5) stop();
            }
            if (voice == null) {
                // A managed extra audio stream, just like the editor's vocals.
                // Flixel's global mute, pause-on-focus-loss and volume all work.
                voice = new FlxSound();
                voice.loadEmbedded(sound);
                voice.volume = 0.55;
                FlxG.sound.list.add(voice);
                voice.play(true, Math.max(0, time));
                lastSync = now;
                driftFrames = 0;
            }
            return true;
        } catch (e:Dynamic) {
            playbackFailed = true;
            stop();
            Logger.warn("Chart hitsound: synchronized playback unavailable: " + e);
            return false;
        }
    }

    public function stop():Void {
        if (voice != null) {
            try {
                voice.stop();
                FlxG.sound.list.remove(voice, true);
                voice.destroy();
            } catch (_:Dynamic) {}
            voice = null;
        }
        driftFrames = 0;
    }

    function release():Void {
        stop();
        sound = null;
        mix = null;
        if (buffer != null) {
            try { buffer.dispose(); } catch (_:Dynamic) {}
            buffer = null;
        }
    }

    public function destroy():Void {
        release();
        times = [];
        sample = null;
        available = false;
        dirty = false;
    }
}
