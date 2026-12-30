package system.python;

#if sys
import system.AssetCatalog;
import system.ModSupport.ModPaths;
import openfl.utils.AssetType;
using StringTools;

/** Python uses the existing data layout, including OpenFL libraries and ZIP mods. */
class PythonPaths {
    public static function isPython(path:String):Bool {
        return path != null && path.toLowerCase().endsWith(".py");
    }

    public static function allowed(path:String):Bool {
        if (!isPython(path)) return false;
        // Only first-party asset paths bypass the explicit mod opt-in.
        var normal = path.replace("\\", "/");
        if (normal.startsWith("zip://") || normal.startsWith(ModPaths.modDirectory)) return Config.pythonModScripts;
        return normal.startsWith("assets/") || normal.indexOf(":assets/") >= 0 || Config.pythonModScripts;
    }

    public static function find(relative:String):String {
        if (!AssetCatalog.validRelative(relative)) return null;
        if (Config.pythonModScripts) {
            var mod = ModPaths.modFolder("data/" + relative);
            if (AssetCatalog.exists(mod, AssetType.TEXT)) return mod;
        }
        var path = AssetCatalog.basePath("data/" + relative, null, AssetType.TEXT);
        return AssetCatalog.exists(path, AssetType.TEXT) ? path : null;
    }

    public static function globalScripts():Array<String> {
        var result:Array<String> = [];
        var seen:Map<String,Bool> = new Map();
        for (folder in ["data/scripts","data/modcharts","data/events","data/notes","data/notetypes"]) {
            var entries = AssetCatalog.baseFiles(folder, ["py"]);
            if (Config.pythonModScripts) entries = entries.concat(AssetCatalog.modFiles(folder, ["py"]));
            for (entry in entries) {
                var key = folder + "/" + entry.source + "/" + entry.relative.toLowerCase();
                if (seen.exists(key)) continue;
                seen.set(key, true);
                result.push(entry.path);
            }
        }
        return result;
    }

    public static function hookPaths(relative:String):Array<String> {
        var result:Array<String> = [];
        var base = AssetCatalog.basePath("data/" + relative, null, AssetType.TEXT);
        if (AssetCatalog.exists(base, AssetType.TEXT)) result.push(base);
        if (Config.pythonModScripts) {
            for (mod in ModPaths.getModFolders()) {
                if (!mod.enabled) continue;
                var path = ModPaths.modPath(mod.folder, "data/" + relative);
                if (AssetCatalog.exists(path, AssetType.TEXT)) result.push(path);
            }
        }
        return result;
    }

    /** For explicit state selection, keep HScript compatibility and prefer an enabled mod. */
    public static function custom(relative:String):String {
        if (isPython(relative)) return find(relative);
        if (relative.endsWith(".hx")) relative = relative.substr(0, relative.length - 3);
        var hx = ModPaths.script("data/" + relative);
        if (hx != null) return hx;
        var py = find(relative + ".py");
        return py != null ? py : AssetCatalog.basePath("data/" + relative + ".hx", null, AssetType.TEXT);
    }
}
#end
