package game;

import flixel.FlxSprite;
import flixel.graphics.frames.FlxAtlasFrames;
import system.AssetCatalog;
import system.StageAssets;
import system.Song.SwagSong;
import game.Event.ChartEvent;

using StringTools;

/** Visual definition only. Note types continue to own hit/miss behaviour. */
class NoteSkin {
    public var id(default, null):String;
    public var name(default, null):String;
    public var spritePath(default, null):String;
    public var scale(default, null):Float;
    public var antialiasing(default, null):Bool;
    public var statics(default, null):Array<String>;
    public var pressed(default, null):Array<String>;
    public var confirm(default, null):Array<String>;
    public var scroll(default, null):Array<String>;
    public var hold(default, null):Array<String>;
    public var holdEnd(default, null):Array<String>;
    public var atlas(default, null):FlxAtlasFrames;

    static var cache:Map<String, NoteSkin> = new Map();
    static var failed:Map<String, Bool> = new Map();
    static var stockCache:NoteSkin;
    static var defaultChecked:Bool = false;
    static var defaultSkin:NoteSkin;
    public static var colors(default, null):Array<String> = ["purple", "blue", "green", "red"];

    public static function clearCache():Void {
        cache = new Map();
        failed = new Map();
        stockCache = null;
        defaultChecked = false;
        defaultSkin = null;
    }

    public static function normalize(id:String):String {
        if (id == null) return "";
        var key = id.trim().toLowerCase();
        if (key.endsWith(".json")) key = key.substr(0, key.length - 5);
        return key;
    }

    public static function isChangeEvent(name:String):Bool {
        if (name == null) return false;
        return (~/[\s_-]+/g).replace(name.trim().toLowerCase(), "") == "changenoteskin";
    }

    /** The documented ID is Value 1. Accept an older/accidental Value 2 too
        when Value 1 is blank (or the legacy all-sides selector). */
    public static function eventSkinId(event:ChartEvent):String {
        if (event == null) return "";
        var first = normalize(event.variable1);
        var second = normalize(event.variable2);
        return (first == "" || first == "all") && second != "" ? second : first;
    }

    /** Resolve reset, vanilla, and invalid IDs consistently in gameplay/preview. */
    public static function isLoadable(id:String):Bool {
        return !isReset(id) && !isVanilla(id);
    }

    /** A new play/edit session must re-read JSON, including previously failed
        definitions. Existing sprites retain their atlas references. */
    public static function beginSession():Void {
        clearCache();
    }

    public static function isReset(id:String):Bool {
        var key = normalize(id);
        return key == "" || key == "default";
    }

    public static function isVanilla(id:String):Bool return normalize(id) == "vanilla";

    static function array(value:Dynamic, field:String):Array<String> {
        var raw:Dynamic = Reflect.field(value, field);
        if (!Std.isOfType(raw, Array)) throw field + " must be an array";
        var entries:Array<Dynamic> = cast raw;
        if (entries.length != 4) throw field + " needs 4 prefixes (LEFT, DOWN, UP, RIGHT)";
        var result:Array<String> = [];
        for (entry in entries) {
            if (!Std.isOfType(entry, String) || Std.string(entry).trim() == "") throw "Empty/invalid " + field + " prefix";
            result.push(cast entry);
        }
        return result;
    }

    static function usable(skin:NoteSkin):Bool {
        return skin != null && skin.atlas != null && skin.atlas.parent != null && skin.atlas.parent.bitmap != null;
    }

    function new(id:String, data:Dynamic) {
        this.id = id;
        var rawName:Dynamic = Reflect.field(data, "name");
        name = Std.isOfType(rawName, String) ? cast rawName : id;
        var path:Dynamic = Reflect.field(data, "spritePath");
        if (!Std.isOfType(path, String) || Std.string(path).trim() == "") throw "Missing spritePath";
        spritePath = cast path;
        var rawScale:Dynamic = Reflect.field(data, "scale");
        scale = rawScale == null ? 0.7 : Std.parseFloat(Std.string(rawScale));
        if (!Math.isFinite(scale) || scale <= 0 || scale > 10) throw "Invalid scale (expected 0 < scale <= 10)";
        var rawAA:Dynamic = Reflect.field(data, "antialiasing");
        if (rawAA != null && !Std.isOfType(rawAA, Bool)) throw "antialiasing must be a boolean";
        antialiasing = rawAA == null ? true : cast rawAA;

        var strums:Dynamic = Reflect.field(data, "strumAnims");
        var notes:Dynamic = Reflect.field(data, "noteAnims");
        if (strums == null || notes == null) throw "Missing strumAnims or noteAnims";
        statics = array(strums, "statics");
        pressed = array(strums, "pressed");
        confirm = array(strums, "confirm");
        scroll = array(notes, "scroll");
        hold = array(notes, "hold");
        holdEnd = array(notes, "end");

        atlas = StageAssets.atlas(spritePath);
        if (atlas == null || atlas.frames == null) throw "Missing atlas " + spritePath;
        // Compatibility with atlases that name their resting arrows as a frame
        // of the press animation (e.g. the pixel atlas shipped by a mod).
        // Do not guess for arbitrary prefix names: only the old documented names.
        var directions = ["left", "down", "up", "right"];
        for (lane in 0...4) {
            var prefix = statics[lane];
            if (!hasPrefix(prefix) && prefix == "arrow static " + directions[lane]) {
                var candidates = ["arrow" + directions[lane].toUpperCase(), directions[lane] + " press0002"];
                for (candidate in candidates) if (hasPrefix(candidate)) {
                    statics[lane] = candidate;
                    Logger.info("Noteskin " + id + ": static " + directions[lane] + " -> " + candidate);
                    break;
                }
            }
        }
        for (list in [statics, pressed, confirm, scroll, hold, holdEnd]) for (prefix in list)
            if (!hasPrefix(prefix)) throw 'Missing animation prefix "' + prefix + '" in ' + spritePath;
    }

    function hasPrefix(prefix:String):Bool {
        for (frame in atlas.frames)
            if (frame.name != null && frame.name.startsWith(prefix)) return true;
        return false;
    }

    public static function load(id:String):NoteSkin {
        id = normalize(id);
        if (id == "" || isVanilla(id)) return null;
        if (!(~/^[a-z0-9_-]+$/.match(id))) {
            Logger.warn("Invalid noteskin ID: " + id);
            return null;
        }
        if (usable(cache.get(id))) return cache.get(id);
        if (failed.exists(id)) return null;
        try {
            var path = AssetCatalog.dataPath("notes/" + id + ".json", true);
            if (path == null) throw "JSON not found";
            var data:Dynamic = haxe.Json.parse(AssetCatalog.readText(path));
            if (data == null) throw "Empty JSON";
            // default.json may be a small alias rather than a full definition.
            var alias:Dynamic = Reflect.field(data, "skin");
            if (id == "default" && Std.isOfType(alias, String)) {
                var target = normalize(cast alias);
                if (target == "default" || target == "") throw "Recursive/empty default alias";
                if (target == "vanilla") return null;
                var resolved = load(target);
                if (resolved == null) throw "Default alias could not load " + target;
                cache.set(id, resolved);
                return resolved;
            }
            var skin = new NoteSkin(id, data);
            cache.set(id, skin);
            Logger.info("Noteskin loaded: " + id + " | JSON=" + path + " | atlas=" + skin.spritePath);
            return skin;
        } catch (e:Dynamic) {
            failed.set(id, true);
            Logger.warn("Noteskin " + id + ": " + e);
        }
        return null;
    }

    public static function modDefault():NoteSkin {
        if (defaultChecked && (defaultSkin == null || usable(defaultSkin))) return defaultSkin;
        defaultChecked = true;
        defaultSkin = AssetCatalog.dataPath("notes/default.json", true) == null ? null : load("default");
        return defaultSkin;
    }

    public static function forSong(song:SwagSong):NoteSkin {
        var id = song == null ? "" : normalize(song.noteSkin);
        if (isVanilla(id)) return null;
        if (!isReset(id)) {
            var skin = load(id);
            if (skin != null) return skin;
        }
        return modDefault();
    }

    /** Stock atlas for menus, or a more robust fallback to the legacy default. */
    public static function stock():NoteSkin {
        if (usable(stockCache)) return stockCache;
        if (failed.exists("@stock")) return null;
        for (path in ["NOTE_assets", "shared:NOTE_assets", "preload:NOTE_assets"]) {
            try {
                stockCache = new NoteSkin("vanilla", {
                    name:"Default", spritePath:path, scale:0.7, antialiasing:true,
                    strumAnims:{
                        statics:["arrowLEFT","arrowDOWN","arrowUP","arrowRIGHT"],
                        pressed:["left press","down press","up press","right press"],
                        confirm:["left confirm","down confirm","up confirm","right confirm"]
                    },
                    noteAnims:{
                        scroll:["purple0","blue0","green0","red0"],
                        hold:["purple hold piece","blue hold piece","green hold piece","red hold piece"],
                        end:["pruple end hold","blue hold end","green hold end","red hold end"]
                    }
                });
                return stockCache;
            } catch (e:Dynamic) {
                Logger.warn("Default noteskin " + path + ": " + e);
            }
        }
        failed.set("@stock", true);
        return null;
    }

    public function defineStrum(sprite:FlxSprite, lane:Int):Void {
        sprite.frames = atlas;
        sprite.animation.addByPrefix("static", statics[lane], 24, false);
        sprite.animation.addByPrefix("pressed", pressed[lane], 24, false);
        sprite.animation.addByPrefix("confirm", confirm[lane], 24, false);
        sprite.animation.addByPrefix("noteIdle", scroll[lane], 24, false);
        for (i in 0...4) sprite.animation.addByPrefix(colors[i], statics[i], 24, false);
        sprite.scale.set(scale, scale);
        sprite.antialiasing = antialiasing;
        sprite.animation.play("static", true);
        sprite.updateHitbox();
    }

    public function defineNote(sprite:FlxSprite):Void {
        sprite.frames = atlas;
        for (i in 0...4) {
            sprite.animation.addByPrefix(colors[i] + "Scroll", scroll[i], 24, false);
            sprite.animation.addByPrefix(colors[i] + "hold", hold[i], 24, false);
            sprite.animation.addByPrefix(colors[i] + "holdend", holdEnd[i], 24, false);
        }
        sprite.scale.set(scale, scale);
        sprite.antialiasing = antialiasing;
    }
}
