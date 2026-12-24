package game;

import openfl.utils.Assets;

using StringTools;

/** Resolve Adobe JSON and PNG directly from disk, OpenFL or a ZIP mod.
    No temporary atlas folder or third-party loader is required. */
class CharacterAtlasSource {
    public static function locate(key:String):String {
        if (key == null || key == "") return null;
        var relative = "images/" + key;
        #if sys
        for (mod in ModPaths.getModFolders()) if (mod.enabled) {
            var root = ModPaths.modPath(mod.folder, relative);
            if (ModPaths.isDirectory(root) && ModPaths.exists(ModPaths.modPath(mod.folder, relative + "/Animation.json")))
                return root;
        }
        #end
        for (library in [null, "shared", "default"]) {
            var json = Paths.file(relative + "/Animation.json", TEXT, library);
            var root = json.substr(0, json.length - "/Animation.json".length);
            #if sys
            // A native installation can expose a library file as a plain path.
            var colon = root.indexOf(":");
            if (colon >= 0) {
                var physical = root.substr(colon + 1);
                if (exists(physical + "/Animation.json")) return physical;
            }
            #end
            if (exists(json)) return root;
        }
        #if sys
        var root = Paths.getPreloadPath(relative);
        if (exists(root + "/Animation.json")) return root;
        #end
        var match=system.AssetCatalog.basePath(relative+"/Animation.json",null,openfl.utils.AssetType.TEXT);
        if (match!=null) {
            var disk=system.AssetCatalog.diskPath(match);
            if (disk!=null) match=disk;
            return match.substr(0,match.length-"/Animation.json".length);
        }
        return null;
    }

    public static function exists(path:String):Bool {
        return system.AssetCatalog.exists(path);
    }

    static function readRaw(path:String):String {
        return system.AssetCatalog.readText(path);
    }

    public static function read(path:String):String {
        return AdobeAtlasLayout.stripBom(readRaw(path));
    }

    public static function children(root:String):Array<String> {
        #if sys
        if (ModPaths.isDirectory(root)) return ModPaths.readDirectory(root);
        var colon = root.indexOf(":");
        if (colon >= 0 && ModPaths.isDirectory(root.substr(colon + 1)))
            return ModPaths.readDirectory(root.substr(colon + 1));
        #end
        var children:Array<String> = [];
        var prefix = root + "/";
        for (id in Assets.list()) if (id.startsWith(prefix)) {
            var child = id.substr(prefix.length);
            if (child.indexOf("/") == -1 && children.indexOf(child) == -1) children.push(child);
        }
        return children;
    }

}
