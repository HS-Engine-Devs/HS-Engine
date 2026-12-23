package states.editors.charting;

import haxe.Json;
import system.Song.SwagSong;
import states.editors.charting.ChartEditorCatalog.ChartFile;
import openfl.utils.Assets;

using StringTools;

/** Safe chart loading for editor navigation; honors loose and ZIP mods. */
class ChartEditorDocument
{
    public static function parse(raw:String):SwagSong
    {
        var song:SwagSong = cast Json.parse(raw).song;
        if (song == null || song.song == null || song.song.trim() == "" || song.notes == null || !Std.isOfType(song.notes, Array))
            throw "Invalid chart";
        if (song.events != null && !Std.isOfType(song.events, Array)) throw "Invalid chart events";
        for (section in song.notes) {
            if (section == null || (section.sectionNotes != null && !Std.isOfType(section.sectionNotes, Array)))
                throw "Invalid chart section";
            if (section.sectionNotes != null) {
                for (note in section.sectionNotes)
                    if (note == null || !Std.isOfType(note, Array) || (cast note:Array<Dynamic>).length < 2)
                        throw "Invalid chart note";
            }
        }
        if (song.player1 == null || song.player1 == "") song.player1 = "bf";
        if (song.player2 == null || song.player2 == "") song.player2 = "dad";
        if (!(song.speed > 0) || !Math.isFinite(song.speed)) song.speed = 1;
        return song;
    }

    public static function load(name:String, ?file:String):SwagSong
    {
        var key = name.trim().toLowerCase();
        if (key == "") throw "Empty song name";
        var path = "charts/" + key + "/" + (file == null ? key : file.toLowerCase());
        var raw:String = null;
        #if sys
        var modPath = ModPaths.data(path);
        if (ModPaths.exists(modPath)) raw = ModPaths.readContent(modPath);
        if (raw == null && sys.FileSystem.exists(Paths.json(path)))
            raw = sys.io.File.getContent(Paths.json(path));
        #end
        if (raw == null) raw = lime.utils.Assets.getText(Paths.json(path));
        return decodeChart(raw);
    }

    public static function loadFile(choice:ChartFile):SwagSong {
        var raw:String = null;
        #if sys
        if (!choice.asset) raw = ModPaths.readContent(choice.path);
        #end
        if (raw == null) raw = Assets.getText(choice.path);
        return decodeChart(raw);
    }

    static function decodeChart(raw:String):SwagSong {
        if (raw == null) throw "Chart not found";
        // Preserve the engine's compatibility with trailing garbage, without an unbounded loop.
        var end = raw.lastIndexOf("}");
        if (end < 0) throw "Invalid chart JSON";
        var song = parse(raw.substr(0, end + 1));
        song.validScore = true;
        return song;
    }

    /** Prepare only the selected sound. Base game songs often use a lazy-loaded manifest. */
    public static function prepareAudio(song:SwagSong, ready:Void->Void, failed:String->Void):Void {
        function finishWithVoices():Void {
            // Voice tracks are optional for chart editing; load them if present.
            if (!song.needsVoices) { ready(); return; }
            try {
                var value:Dynamic = Paths.voices(song.song);
                if (value == null || !Std.isOfType(value, String)) { ready(); return; }
                var path:String = cast value;
                if (!Assets.exists(path) || Assets.cache.hasSound(path)) { ready(); return; }
                Assets.loadSound(path).onComplete(function(_) ready()).onError(function(_) ready());
            } catch (e:Dynamic) {
                ready();
            }
        }
        function loadInstrumental():Void {
            try {
                var value:Dynamic = Paths.inst(song.song);
                if (value == null) { failed("Missing instrumental: " + song.song); return; }
                if (!Std.isOfType(value, String)) {
                    finishWithVoices();
                    return;
                }
                var path:String = cast value;
                if (!Assets.exists(path)) { failed("Missing instrumental: " + song.song); return; }
                if (Assets.cache.hasSound(path)) { finishWithVoices(); return; }
                Assets.loadSound(path).onComplete(function(sound) {
                    if (sound == null) failed("Could not decode instrumental");
                    else finishWithVoices();
                }).onError(function(error) failed("Could not load instrumental"));
            } catch (e:Dynamic) {
                failed("Could not load instrumental: " + song.song);
            }
        }
        try {
            var value:Dynamic = Paths.inst(song.song);
            if (value != null && !Std.isOfType(value, String)) { finishWithVoices(); return; }
            if (lime.utils.Assets.getLibrary("songs") != null) {
                loadInstrumental();
                return;
            }
            LoadingState.initSongsManifest().onComplete(function(_) loadInstrumental())
                .onError(function(_) failed("Songs library unavailable"));
        } catch (e:Dynamic) {
            failed("Could not prepare instrumental");
        }
    }

    public static function hasAudio(song:SwagSong):Bool
    {
        if (song == null || song.song == null || song.song.trim() == "") return false;
        try {
            var inst:Dynamic = Paths.inst(song.song);
            return inst != null && (!Std.isOfType(inst, String) || openfl.Assets.exists(cast inst));
        } catch (e:Dynamic) {
            return false;
        }
    }
}
