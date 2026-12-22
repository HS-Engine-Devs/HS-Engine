package states.editors.charting;

import flixel.system.FlxSound;
import lime.media.AudioBuffer;
import lime.utils.Assets as LimeAssets;
import lime.utils.Bytes;
#if (sys && !flash)
import lime.media.vorbis.VorbisFile;
#end

/** One independent waveform decoder per loaded track. Audio is never played,
    sought or modified while analysing it. Consume small chunks on update(). */
class ChartAudioWaveform {
    public var envelope(default, null):ChartWaveformEnvelope;
    public var ready(default, null):Bool = false;
    public var error(default, null):String = "";
    public var expectedMs(default, null):Float;

    var buffer:AudioBuffer;
    var owned:Bool = false;
    var bufferOffset:Int = 0;
    var frameBytes:Int = 0;
    var bits:Int = 16;
    var encoded:Bytes;

    #if (sys && !flash)
    var vorbis:VorbisFile;
    var scratch:Bytes;
    #end

    public function new(song:String, track:String, playback:FlxSound) {
        expectedMs = playback != null ? playback.length : 0;
        var relative = "songs/" + song.toLowerCase() + "/" + track;
        var local = "assets/" + relative + "." + Paths.SOUND_EXT;
        var id = "songs:" + local;
        var path:String = null;
        var hasMod = false;

        #if sys
        try {
            var mod = ModPaths.sound(relative);
            if (ModPaths.exists(mod)) {
                path = ModPaths.physicalPath(mod);
                hasMod = true;
            }
        } catch (e:Dynamic) {}
        if (path == null) {
            try {
                var assetPath = LimeAssets.getPath(id);
                if (assetPath != null && sys.FileSystem.exists(assetPath)) path = assetPath;
                else if (sys.FileSystem.exists(local)) path = local;
            } catch (e:Dynamic) {}
        }
        #end

        // Open a separate Vorbis decoder. A streamed OGG playback AudioBuffer
        // can have no PCM data, even when the song plays perfectly.
        #if (sys && !flash)
        try {
            if (path != null && StringTools.endsWith(path.toLowerCase(), ".ogg")) {
                vorbis = VorbisFile.fromFile(path);
            } else if (path == null && !hasMod && Paths.SOUND_EXT == "ogg") {
                encoded = LimeAssets.getBytes(id);
                if (encoded != null && encoded.length > 0) vorbis = VorbisFile.fromBytes(encoded);
            }
            if (vorbis != null) {
                var info = vorbis.info();
                if (info != null && info.rate > 0 && info.channels > 0 && info.channels <= 8) {
                    envelope = new ChartWaveformEnvelope(info.rate, info.channels);
                    frameBytes = info.channels * 2;
                    scratch = Bytes.alloc(32768);
                    return;
                }
                closeVorbis();
            }
        } catch (e:Dynamic) {
            closeVorbis();
            Logger.log("Chart waveform: Vorbis source unavailable: " + e);
        }
        #end

        // Other formats / packed assets: use an independent decoded PCM buffer.
        try {
            if (path != null) buffer = AudioBuffer.fromFile(path);
            else if (!hasMod) {
                if (encoded == null) encoded = LimeAssets.getBytes(id);
                if (encoded != null && encoded.length > 0) buffer = AudioBuffer.fromBytes(encoded);
            }
            owned = buffer != null;
        } catch (e:Dynamic) {
            Logger.log("Chart waveform: independent audio decode unavailable: " + e);
        }

        if (!validBuffer(buffer)) {
            releaseBuffer();
            // Last resort: a playback buffer that actually contains decoded PCM.
            #if !flash
            try {
                @:privateAccess
                if (playback != null && playback._sound != null) buffer = playback._sound.__buffer;
            } catch (e:Dynamic) {}
            #end
        }
        if (!validBuffer(buffer)) {
            fail("PCM unavailable for " + track);
            return;
        }
        bits = buffer.bitsPerSample;
        frameBytes = (bits >> 3) * buffer.channels;
        envelope = new ChartWaveformEnvelope(buffer.sampleRate, buffer.channels);
    }

    function validBuffer(value:AudioBuffer):Bool {
        if (value == null || value.data == null || value.data.length == 0
            || value.sampleRate <= 0 || value.channels <= 0 || value.channels > 8) return false;
        // Lime's audio buffer stores PCM, but never interpret arbitrary bytes
        // (e.g. an OggS stream) as samples.
        if (value.data.length >= 4 && value.data[0] == 79 && value.data[1] == 103
            && value.data[2] == 103 && value.data[3] == 83) return false;
        var b = value.bitsPerSample;
        if (b != 8 && b != 16 && b != 24 && b != 32) return false;
        var frameSize = (b >> 3) * value.channels;
        if (value.data.length < frameSize) return false;
        var duration = value.data.length * 1000.0 / frameSize / value.sampleRate;
        // A decoded buffer should cover roughly the loaded track, not just
        // a single streaming block or encoded byte count.
        return expectedMs < 1000 || duration >= expectedMs * 0.75;
    }

    public function pump():Void {
        if (ready || error != "" || envelope == null) return;
        try {
            var until = haxe.Timer.stamp() + 0.004;
            var budget = 32768;
            do {
                #if (sys && !flash)
                if (vorbis != null) {
                    var bytesToRead = Std.int(Math.min(scratch.length, Math.min(4096, budget) * frameBytes));
                    bytesToRead -= bytesToRead % frameBytes;
                    var got = vorbis.read(scratch, 0, bytesToRead, false, 2, true);
                    if (got < 0) {
                        fail("Vorbis decode error");
                        return;
                    }
                    if (got == 0) { complete(); return; }
                    var frames = Std.int(got / frameBytes);
                    if (frames <= 0 || got % frameBytes != 0) { fail("Incomplete PCM frame"); return; }
                    envelope.addPCM(function(i) return scratch.get(i), 0, frames, 16);
                    budget -= frames;
                } else
                #end
                if (buffer != null) {
                    var data = buffer.data;
                    var frames = Std.int(Math.min(Math.min(4096, budget),
                        Math.floor((data.length - bufferOffset) / frameBytes)));
                    if (frames <= 0) { complete(); return; }
                    envelope.addPCM(function(i) return data[i], bufferOffset, frames, bits);
                    bufferOffset += frames * frameBytes;
                    budget -= frames;
                } else {
                    fail("Missing audio samples");
                    return;
                }
            } while (budget > 0 && haxe.Timer.stamp() < until);
        } catch (e:Dynamic) {
            fail("Could not decode audio: " + e);
        }
    }

    public function progress():Int {
        if (ready) return 100;
        if (envelope == null || expectedMs <= 0) return 0;
        return Std.int(Math.min(95, Math.floor(envelope.durationMs / expectedMs * 20) * 5));
    }

    function complete():Void {
        envelope.finish();
        if (envelope.totalFrames == 0) { fail("Audio contains no PCM samples"); return; }
        if (expectedMs >= 1000 && envelope.durationMs < expectedMs * 0.75) {
            fail("Incomplete decoded audio");
            return;
        }
        ready = true;
        close();
    }

    function fail(message:String):Void {
        error = message;
        Logger.log("Chart waveform: " + message);
        close();
    }

    function releaseBuffer():Void {
        if (owned && buffer != null) {
            try { buffer.dispose(); } catch (e:Dynamic) {}
        }
        buffer = null;
        owned = false;
    }

    #if (sys && !flash)
    function closeVorbis():Void {
        if (vorbis != null) {
            try { vorbis.clear(); } catch (e:Dynamic) {}
            vorbis = null;
        }
        scratch = null;
    }
    #end

    public function close():Void {
        #if (sys && !flash)
        closeVorbis();
        #end
        releaseBuffer();
        encoded = null;
    }
}
