package system;

import haxe.Json;
import openfl.media.Sound;
import openfl.utils.Assets;
import openfl.utils.AssetType;

using StringTools;

/** Local-only mods, asset libraries and loose files; broken optional assets
    never prevent the player from retrying or returning to the menu. */
class GameOverAssets
{
    public static function loadProfile(profile:GameOverProfile, stage:String, player:String, song:String):Void
    {
        var files = ["gameover/default.json"];
        if (AssetCatalog.validRelative(stage)) files.push("gameover/stages/" + stage + ".json");
        if (AssetCatalog.validRelative(player)) files.push("gameover/characters/" + player + ".json");
        if (AssetCatalog.validRelative(song)) files.push("charts/" + song + "/gameover.json");
        for (file in files) {
            try {
                var path = AssetCatalog.dataPath(file, true);
                if (path == null) continue;
                var raw = game.AdobeAtlasLayout.stripBom(AssetCatalog.readText(path)).trim();
                if (!profile.apply(Json.parse(raw))) throw "Expected a JSON object";
                Logger.info("Game over profile: " + path);
            } catch (e:Dynamic) {
                Logger.warn("Invalid game over profile " + file + ": " + e);
            }
        }
    }

    public static function characterExists(id:String):Bool
    {
        if (!AssetCatalog.validRelative(id)) return false;
        return AssetCatalog.dataPath("characters/" + id + ".json", true) != null
            || AssetCatalog.dataPath("characters/" + id + ".txt", true) != null;
    }

    /** A key is relative to sounds/ or music/. Optional library:key overrides
        audioLibrary. Mods win first; standard paths remain valid. */
    public static function audio(key:String, library:String, preferMusic:Bool):Sound
    {
        if (key == null || key == "") return null;
        var colon = key.indexOf(":");
        if (colon >= 0) {
            library = key.substr(0, colon);
            key = key.substr(colon + 1);
        }
        if (library != null && library != "" && !(~/^[A-Za-z0-9_-]+$/.match(library))) return null;
        if (key.toLowerCase().endsWith("." + Paths.SOUND_EXT))
            key = key.substr(0, key.length - Paths.SOUND_EXT.length - 1);
        if (!AssetCatalog.validRelative(key)) return null;
        var folders = preferMusic ? ["music", "sounds"] : ["sounds", "music"];
        if (key.startsWith("music/") || key.startsWith("sounds/")) {
            var slash = key.indexOf("/");
            folders = [key.substr(0, slash)];
            key = key.substr(slash + 1);
        }
        if (!AssetCatalog.validRelative(key)) return null;
        for (folder in folders) {
            var relative = folder + "/" + key + "." + Paths.SOUND_EXT;
            #if sys
            var mod = ModPaths.modFolder(relative);
            var custom = loadAudio(mod);
            if (custom != null) return custom;
            #end
            var kind = folder == "music" ? AssetType.MUSIC : AssetType.SOUND;
            var candidates:Array<String> = [];
            if (library != null && library != "")
                candidates.push(AssetCatalog.basePath(relative, library, kind));
            candidates.push(Paths.file(relative, kind));
            candidates.push(AssetCatalog.basePath(relative, null, kind));
            for (candidate in candidates) {
                var sound = loadAudio(candidate);
                if (sound != null) return sound;
            }
        }
        Logger.warn("Game over audio not found: " + key + " (library=" + library + ")");
        return null;
    }

    static function loadAudio(path:String):Sound
    {
        if (path == null || path == "") return null;
        try {
            if (Assets.exists(path)) {
                var asset = Assets.getSound(path);
                if (asset != null) return asset;
            }
            #if sys
            var disk = AssetCatalog.diskPath(path);
            if (disk != null) return Sound.fromFile(ModPaths.physicalPath(disk));
            #end
        } catch (e:Dynamic) {
            Logger.warn("Game over audio " + path + ": " + e);
        }
        return null;
    }
}
