package system;

import openfl.utils.Assets;
import openfl.utils.AssetType;
import haxe.io.Path;
using StringTools;

typedef EngineAssetEntry = {
    var relative:String;
    var path:String;
    var library:String;
    var source:String;
    var embedded:Bool;
}

/** One discovery/read API for unpacked assets, OpenFL libraries and enabled mods. */
class AssetCatalog {
    static function matches(file:String,extensions:Array<String>):Bool {
        var ext=Path.extension(file).toLowerCase();
        return extensions.indexOf(ext)>=0;
    }

    /** Decode an OpenFL asset ID, including named libraries such as week1 and shared. */
    public static function identify(id:String,folder:String):EngineAssetEntry {
        if (id==null) return null;
        var normalized=id.replace("\\","/");
        var library="preload";
        var colon=normalized.indexOf(":");
        var path=normalized;
        if (colon>=0) {
            var prefix=normalized.substr(0,colon);
            path=normalized.substr(colon+1);
            if (prefix!="default" && prefix!="preload") library=prefix;
        }
        if (!path.startsWith("assets/")) return null;
        path=path.substr("assets/".length);
        var relative:String;
        if (path.startsWith(folder+"/")) {
            relative=path.substr(folder.length+1);
        } else {
            var slash=path.indexOf("/");
            if (slash<0) return null;
            var root=path.substr(0,slash);
            var rest=path.substr(slash+1);
            if (!rest.startsWith(folder+"/")) return null;
            if (library=="preload" && root!="preload" && root!="default") library=root;
            relative=rest.substr(folder.length+1);
        }
        if (relative=="" || !validRelative(relative)) return null;
        return {relative:relative,path:id,library:library,source:"assets/"+library,embedded:true};
    }

    public static function validRelative(value:String):Bool {
        if (value==null || value=="" || value.indexOf(":")>=0 || value.indexOf("\\")>=0) return false;
        for (part in value.split("/")) if (part=="" || part=="." || part=="..") return false;
        return true;
    }

    static function order(a:EngineAssetEntry,b:EngineAssetEntry):Int {
        var rankA=a.library=="preload" ? 0 : a.library=="shared" ? 1 : 2;
        var rankB=b.library=="preload" ? 0 : b.library=="shared" ? 1 : 2;
        if (rankA!=rankB) return rankA-rankB;
        var libraryOrder=Reflect.compare(a.library,b.library);
        return libraryOrder!=0 ? libraryOrder : Reflect.compare(a.relative.toLowerCase(),b.relative.toLowerCase());
    }

    public static function baseFiles(folder:String,extensions:Array<String>,recursive:Bool=false):Array<EngineAssetEntry> {
        var result:Array<EngineAssetEntry>=[];
        var seen:Map<String,Bool>=new Map();
        function add(entry:EngineAssetEntry):Void {
            if (entry==null || !matches(entry.relative,extensions) || (!recursive && entry.relative.indexOf("/")>=0)) return;
            var key=entry.library+":"+entry.relative;
            if (seen.exists(key)) return;
            seen.set(key,true);
            result.push(entry);
        }
        try {
            for (id in Assets.list()) add(identify(id,folder));
        } catch (e:Dynamic) {Logger.warn("Asset catalog / embedded "+folder+": "+e);}
        #if sys
        function scan(root:String,library:String,rel:String,depth:Int):Void {
            if (depth>16 || !sys.FileSystem.exists(root) || !sys.FileSystem.isDirectory(root)) return;
            try {
                for (file in sys.FileSystem.readDirectory(root)) {
                    var path=Path.join([root,file]).replace("\\","/");
                    var relative=rel=="" ? file : rel+"/"+file;
                    if (sys.FileSystem.isDirectory(path)) {
                        if (recursive) scan(path,library,relative,depth+1);
                    } else add({relative:relative,path:path,library:library,source:"assets/"+library,embedded:false});
                }
            } catch (e:Dynamic) {Logger.warn("Asset catalog / loose "+root+": "+e);}
        }
        scan("assets/"+folder,"preload","",0);
        if (sys.FileSystem.exists("assets") && sys.FileSystem.isDirectory("assets")) {
            try {
                for (library in sys.FileSystem.readDirectory("assets")) {
                    var root="assets/"+library+"/"+folder;
                    if (sys.FileSystem.exists(root) && sys.FileSystem.isDirectory(root))
                        scan(root,library=="preload" || library=="default" ? "preload" : library,"",0);
                }
            } catch (e:Dynamic) {Logger.warn("Asset catalog / libraries: "+e);}
        }
        #end
        result.sort(order);
        return result;
    }

    /** Preserve mod priority, including ZIP mods. */
    public static function modFiles(folder:String,extensions:Array<String>,recursive:Bool=false):Array<EngineAssetEntry> {
        var result:Array<EngineAssetEntry>=[];
        #if sys
        function scan(mod:String,rel:String,depth:Int):Void {
            if (depth>16) return;
            var directory=folder+(rel=="" ? "" : "/"+rel);
            var path=ModPaths.modPath(mod,directory);
            if (!ModPaths.isDirectory(path)) return;
            try {
                for (file in ModPaths.readDirectory(path)) {
                    var relative=rel=="" ? file : rel+"/"+file;
                    var full=ModPaths.modPath(mod,folder+"/"+relative);
                    if (ModPaths.isDirectory(full)) {
                        if (recursive) scan(mod,relative,depth+1);
                    } else if (matches(file,extensions)) {
                        result.push({relative:relative,path:full,library:null,source:mod,embedded:false});
                    }
                }
            } catch (e:Dynamic) {Logger.warn("Asset catalog / mod "+mod+"/"+directory+": "+e);}
        }
        for (mod in ModPaths.getModFolders()) if (mod.enabled) scan(mod.folder,"",0);
        #end
        return result;
    }

    public static function diskPath(path:String):String {
        #if sys
        if (path==null) return null;
        try {
            if (ModPaths.exists(path) && !ModPaths.isDirectory(path)) return path;
        } catch (_:Dynamic) {}
        var colon=path.indexOf(":");
        if (colon>=0) {
            var loose=path.substr(colon+1);
            if (loose.startsWith("assets/")) {
                try {if (sys.FileSystem.exists(loose) && !sys.FileSystem.isDirectory(loose)) return loose;}
                catch (_:Dynamic) {}
            }
        }
        #end
        return null;
    }

    public static function exists(path:String,?type:AssetType):Bool {
        if (path==null || path=="") return false;
        if (diskPath(path)!=null) return true;
        try {return Assets.exists(path,type) || (type==AssetType.TEXT && Assets.exists(path));} catch (_:Dynamic) {}
        return false;
    }

    public static function readText(path:String):String {
        #if sys
        var disk=diskPath(path);
        if (disk!=null) return ModPaths.readContent(disk);
        #end
        if (path!=null && Assets.exists(path)) return Assets.getText(path);
        throw "Asset not found: "+path;
    }

    /** Resolve an exact library when requested, otherwise preload/shared before other libraries. */
    public static function basePath(relative:String,?library:String,?type:AssetType):String {
        if (!validRelative(relative)) return null;
        var libs:Array<String>=library==null ? ["preload","shared"] : [library];
        for (lib in libs) {
            var candidates:Array<String>=lib=="preload" ?
                ["assets/"+relative,"assets/preload/"+relative,"preload:assets/preload/"+relative,"default:assets/"+relative] :
                [Paths.getLibraryPath(relative,lib),"assets/"+lib+"/"+relative];
            for (candidate in candidates) if (exists(candidate,type)) return candidate;
        }
        var slash=relative.lastIndexOf("/");
        if (slash<0) return null;
        var directory=relative.substr(0,slash);
        var name=relative.substr(slash+1);
        for (entry in baseFiles(directory,[Path.extension(name).toLowerCase()]))
            if (entry.relative==name && (library==null || entry.library==library) && exists(entry.path,type)) return entry.path;
        return null;
    }

    /** Normal mod-first lookup for JSON/TXT/HScript. */
    public static function dataPath(relative:String,preferCurrentLevel:Bool=false):String {
        if (!validRelative(relative)) return null;
        #if sys
        var path=ModPaths.modFolder("data/"+relative);
        if (exists(path,AssetType.TEXT)) return path;
        #end
        if (preferCurrentLevel) {
            var current=Paths.file("data/"+relative,AssetType.TEXT);
            if (exists(current,AssetType.TEXT)) return current;
        }
        return basePath("data/"+relative,null,AssetType.TEXT);
    }
}
