package states.editors.charting;

import haxe.io.Path;
import openfl.utils.Assets;

using StringTools;

typedef ChartFile = {
    var folder:String;
    var file:String;
    var difficulty:String;
    var origin:String;
    var path:String;
    var asset:Bool;
    var week:Int;
}

typedef ChartSongEntry = {
    var folder:String;
    var charts:Array<ChartFile>;
}

/** Discover real chart files; don't parse every JSON or load every sound. */
class ChartEditorCatalog {
    public static function scan():Array<ChartSongEntry> {
        var entries:Map<String, ChartSongEntry> = new Map();
        var seen:Map<String, Bool> = new Map();
        var weeks:Map<String, Int> = new Map();

        function readSongList(raw:String, overrideWeek:Bool):Void {
            if (raw == null) return;
            for (line in raw.split("\n")) {
                var parts = line.trim().split(":");
                if (parts.length < 3) continue;
                var week = Std.parseInt(parts[2].trim());
                var key = parts[0].trim().toLowerCase();
                if (key != "" && week != null && week >= 0 && (overrideWeek || !weeks.exists(key)))
                    weeks.set(key, week);
            }
        }
        try {
            readSongList(Assets.getText(Paths.txt("freeplaySonglist")), false);
        } catch (e:Dynamic) {}

        function addChart(folder:String, filename:String, origin:String, path:String, asset:Bool):Void {
            var key = folder.toLowerCase();
            var stem = filename.substr(0, filename.length - 5);
            var id = stem.toLowerCase();
            if (id != key && !id.startsWith(key + "-")) return;
            var unique = key + "/" + id;
            if (seen.exists(unique)) return;
            seen.set(unique, true);
            var entry = entries.get(key);
            if (entry == null) {
                entry = {folder:folder, charts:[]};
                entries.set(key, entry);
            }
            var difficulty = id == key ? "normal" : id.substr(key.length + 1);
            if (difficulty == "") return;
            var week = weeks.exists(key) ? weeks.get(key) : 0;
            entry.charts.push({folder:folder, file:stem, difficulty:difficulty, origin:origin,
                path:path, asset:asset, week:week});
        }

        #if sys
        // Same mod ordering as ModPaths.data: the first enabled source wins for a duplicate chart.
        var mods = ModPaths.getModFolders();
        for (mod in mods) if (mod.enabled) {
            var path = ModPaths.modPath(mod.folder, "data/songList.txt");
            try {
                if (ModPaths.exists(path)) readSongList(ModPaths.readContent(path), false);
            } catch (e:Dynamic) {}
        }
        for (mod in mods) if (mod.enabled) {
            try {
                var root = ModPaths.modPath(mod.folder, "data/charts");
                if (!ModPaths.isDirectory(root)) continue;
                for (folder in ModPaths.readDirectory(root)) {
                    var dir = ModPaths.modPath(mod.folder, "data/charts/" + folder);
                    if (!ModPaths.isDirectory(dir)) continue;
                    for (file in ModPaths.readDirectory(dir)) {
                        if (!file.toLowerCase().endsWith(".json")) continue;
                        var path = ModPaths.modPath(mod.folder, "data/charts/" + folder + "/" + file);
                        if (!ModPaths.isDirectory(path)) addChart(folder, file, mod.folder, path, false);
                    }
                }
            } catch (e:Dynamic) {
                Logger.log("Chart catalog: could not scan " + mod.folder + ": " + e);
            }
        }
        #end

        for (entry in system.AssetCatalog.baseFiles("data/charts",["json"],true)) {
            var parts=entry.relative.split("/");
            if (parts.length==2) addChart(parts[0],parts[1],entry.source,entry.path,entry.embedded);
        }

        var result = [for (entry in entries) if (entry.charts.length > 0) entry];
        result.sort(function(a,b) return Reflect.compare(a.folder.toLowerCase(), b.folder.toLowerCase()));
        for (entry in result) entry.charts.sort(function(a,b) {
            var rankA = difficultyRank(a.difficulty);
            var rankB = difficultyRank(b.difficulty);
            return rankA == rankB ? Reflect.compare(a.difficulty, b.difficulty) : rankA - rankB;
        });
        return result;
    }

    static function difficultyRank(difficulty:String):Int {
        return switch (difficulty) {
            case "easy": 0;
            case "normal": 1;
            case "hard": 2;
            default: 3;
        }
    }

    public static function find(folder:String, file:String):ChartFile {
        if (folder == null || file == null) return null;
        for (entry in scan()) if (entry.folder.toLowerCase() == folder.toLowerCase())
            for (chart in entry.charts) if (chart.file.toLowerCase() == file.toLowerCase()) return chart;
        return null;
    }
}
