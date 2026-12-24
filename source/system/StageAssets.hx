package system;

import flixel.FlxG;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxAtlasFrames;
import openfl.utils.Assets;
import openfl.utils.AssetType;
import openfl.display.BitmapData;
using StringTools;

/** Stage image keys may be plain (legacy mod-first) or explicitly library:key. */
class StageAssets {
    public static function stagePath(id:String,extension:String):String {
        if (!AssetCatalog.validRelative(id)) return null;
        return AssetCatalog.dataPath("stages/"+id+"."+extension);
    }

    static function parseImage(key:String):{key:String,library:String} {
        if (key==null || key=="") throw "Missing stage image";
        var colon=key.indexOf(":");
        var library:String=null;
        if (colon>=0) {
            library=key.substr(0,colon);
            key=key.substr(colon+1);
            if (library=="" || !(~/^[A-Za-z0-9_-]+$/.match(library))) throw "Invalid asset library";
        }
        if (!AssetCatalog.validRelative(key)) throw "Invalid image path: "+key;
        return {key:key,library:library};
    }

    static function imagePath(key:String,library:String):String {
        var rel="images/"+key+".png";
        // Unqualified older stage keys keep the previous current-level behavior.
        if (library==null) {
            var normal=Paths.file(rel,AssetType.IMAGE);
            if (AssetCatalog.exists(normal,AssetType.IMAGE)) return normal;
        }
        return AssetCatalog.basePath(rel,library,AssetType.IMAGE);
    }

    static function graphicAt(path:String):Dynamic {
        if (path==null) throw "Missing stage PNG";
        try {if (Assets.exists(path,AssetType.IMAGE)) return path;} catch (_:Dynamic) {}
        #if sys
        var disk=AssetCatalog.diskPath(path);
        if (disk!=null) {
            var cacheKey="stage-asset:"+disk;
            var existing=FlxG.bitmap.get(cacheKey);
            if (existing!=null) return existing;
            var bitmap=BitmapData.fromBytes(ModPaths.readBytes(disk));
            if (bitmap==null) throw "Cannot decode PNG: "+disk;
            return FlxGraphic.fromBitmapData(bitmap,false,cacheKey);
        }
        #end
        throw "Missing stage PNG: "+path;
    }

    public static function graphic(value:String):Dynamic {
        var spec=parseImage(value);
        #if sys
        if (spec.library==null && ModPaths.exists(ModPaths.image(spec.key))) return Paths.image(spec.key);
        #end
        var path=imagePath(spec.key,spec.library);
        if (path==null) throw "Missing PNG: "+value;
        return graphicAt(path);
    }

    public static function atlas(value:String):FlxAtlasFrames {
        var spec=parseImage(value);
        #if sys
        if (spec.library==null && (ModPaths.exists(ModPaths.image(spec.key)) ||
            ModPaths.exists(ModPaths.modFolder("images/"+spec.key+".xml"))))
            return Paths.getSparrowAtlas(spec.key);
        #end
        var png=imagePath(spec.key,spec.library);
        if (png==null) throw "Missing atlas PNG: "+value;
        // Match the XML to the same asset library/path as the selected PNG.
        var xml=png.substr(0,png.length-4)+".xml";
        if (!AssetCatalog.exists(xml,AssetType.TEXT)) {
            var entry=AssetCatalog.identify(png,"images");
            var library=spec.library!=null ? spec.library : entry==null ? null : entry.library;
            xml=AssetCatalog.basePath("images/"+spec.key+".xml",library,AssetType.TEXT);
        }
        if (xml==null) throw "Missing atlas XML: "+value;
        return FlxAtlasFrames.fromSparrow(graphicAt(png),AssetCatalog.readText(xml));
    }
}
