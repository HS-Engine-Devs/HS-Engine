package system;

using StringTools;

/** A fresh profile per death. The parser is deliberately independent of Flixel. */
class GameOverProfile
{
    public var character:String = "bf";
    public var introAnimation:String = "firstDeath";
    public var loopAnimation:String = "deathLoop";
    public var confirmAnimation:String = "deathConfirm";
    public var characterOffset:Array<Float> = [0, 0];
    public var cameraOffset:Array<Float> = [0, 0];
    public var cameraZoom:Float = 0; // 0 = inherit gameplay zoom
    public var cameraLerp:Float = 0.01;
    public var cameraFollowFrame:Int = 12;
    public var backgroundColor:Int = 0xFF000000;
    public var clearFilters:Bool = true;

    public var audioLibrary:String = "";
    public var lossSound:String = "fnf_loss_sfx";
    public var loopMusic:String = "gameOver";
    public var confirmSound:String = "gameOverEnd";
    public var voiceClips:Array<String> = [];
    public var musicVolume:Float = 1;
    public var sfxVolume:Float = 1;
    public var voiceDuckVolume:Float = 0.2;
    public var voiceFadeDuration:Float = 4;
    public var bpm:Float = 100;
    public var introTimeout:Float = 12;
    public var retryDelay:Float = 0.7;
    public var fadeDuration:Float = 2;
    public var props:Array<GameOverPropProfile> = [];

    public function new() {}

    /** Keep the existing engine presets, but no stage-specific branches in the screen. */
    public static function legacy(stage:String, song:String, week:Int, ?playerWithDeath:String):GameOverProfile
    {
        var p = new GameOverProfile();
        switch (stage) {
            case "school" | "schoolEvil":
                p.character = "bf-pixel-dead";
                p.lossSound += "-pixel";
                p.loopMusic += "-pixel";
                p.confirmSound += "-pixel";
            case "phillyStreets" | "phillyBlazin":
                p.character = stage == "phillyBlazin" ? "pico-blazin" : "pico-playable";
                p.cameraOffset = stage == "phillyBlazin" ? [0.0, 120.0] : [-120.0, 0.0];
                p.audioLibrary = "weekend1";
                p.lossSound = "fnf_loss_sfx-pico-gutpunch";
                p.loopMusic = "gameOver-pico";
                p.confirmSound = "gameOverEnd-pico";
                if (stage == "phillyStreets") {
                    var legacyProps:Array<Dynamic> = [
                    {id: "knife", image: "NeneKnifeToss", anchor: "gf", offset: [135, -20],
                        animation: "knife toss", hideOnFinish: true, behindCharacter: true},
                    {id: "retry", image: "Pico_Death_Retry", offset: [-70, -270],
                        animation: "Retry Text Loop", loop: true, showFrame: 35,
                        confirmAnimation: "Retry Text Confirm", confirmOffset: [15, 0]}
                    ];
                    p.apply({props: legacyProps});
                }
            default:
                if (playerWithDeath != null && playerWithDeath != "") p.character = playerWithDeath;
        }
        if (song != null && song.toLowerCase() == "stress") p.character = "bf-holding-gf-dead";
        if (week == 7) {
            for (i in 1...26) if ([1, 3, 8, 13, 17, 21].indexOf(i) == -1)
                p.voiceClips.push("jeffGameover/jeffGameover-" + i);
        }
        return p;
    }

    /** Merge only supplied, valid keys. Empty sound names explicitly disable audio.
        Also used by gameplay HScript's gameOverConfigure(profile) callback. */
    public function apply(raw:Dynamic):Bool
    {
        if (!object(raw)) return false;
        character = string(raw, "character", character, false);
        introAnimation = string(raw, "introAnimation", introAnimation);
        loopAnimation = string(raw, "loopAnimation", loopAnimation);
        confirmAnimation = string(raw, "confirmAnimation", confirmAnimation);
        characterOffset = pair(raw, "characterOffset", characterOffset);
        cameraOffset = pair(raw, "cameraOffset", cameraOffset);
        cameraZoom = number(raw, "cameraZoom", cameraZoom, 0, 5);
        cameraLerp = number(raw, "cameraLerp", cameraLerp, 0.001, 1);
        cameraFollowFrame = Std.int(number(raw, "cameraFollowFrame", cameraFollowFrame, 0, 100000));
        backgroundColor = color(raw, "backgroundColor", backgroundColor);
        clearFilters = boolean(raw, "clearFilters", clearFilters);
        audioLibrary = string(raw, "audioLibrary", audioLibrary);
        lossSound = string(raw, "lossSound", lossSound);
        loopMusic = string(raw, "loopMusic", loopMusic);
        confirmSound = string(raw, "confirmSound", confirmSound);
        musicVolume = number(raw, "musicVolume", musicVolume, 0, 1);
        sfxVolume = number(raw, "sfxVolume", sfxVolume, 0, 1);
        voiceDuckVolume = number(raw, "voiceDuckVolume", voiceDuckVolume, 0, 1);
        voiceFadeDuration = number(raw, "voiceFadeDuration", voiceFadeDuration, 0, 30);
        bpm = number(raw, "bpm", bpm, 1, 999);
        introTimeout = number(raw, "introTimeout", introTimeout, 0.1, 60);
        retryDelay = number(raw, "retryDelay", retryDelay, 0, 30);
        fadeDuration = number(raw, "fadeDuration", fadeDuration, 0, 30);

        var voices:Dynamic = Reflect.field(raw, "voiceClips");
        if (Std.isOfType(voices, Array)) {
            var next:Array<String> = [];
            for (v in (cast voices:Array<Dynamic>)) if (Std.isOfType(v, String)) {
                var clip = (cast v:String).trim();
                if (clip != "") next.push(clip);
            }
            voiceClips = next;
        }
        var entries:Dynamic = Reflect.field(raw, "props");
        if (Std.isOfType(entries, Array)) {
            var next:Array<GameOverPropProfile> = [];
            var ids:Map<String, Bool> = new Map();
            for (item in (cast entries:Array<Dynamic>)) {
                var prop = GameOverPropProfile.parse(item);
                if (prop != null && !ids.exists(prop.id)) {
                    ids.set(prop.id, true);
                    next.push(prop);
                }
            }
            props = next;
        }
        return true;
    }

    public static function object(raw:Dynamic):Bool
        return raw != null && Reflect.isObject(raw) && !Std.isOfType(raw, Array) && !Std.isOfType(raw, String);

    public static function string(raw:Dynamic, key:String, fallback:String, allowEmpty:Bool = true):String
    {
        var value:Dynamic = Reflect.field(raw, key);
        if (!Std.isOfType(value, String)) return fallback;
        var result = (cast value:String).trim();
        return result == "" && !allowEmpty ? fallback : result;
    }

    public static function boolean(raw:Dynamic, key:String, fallback:Bool):Bool
    {
        var value:Dynamic = Reflect.field(raw, key);
        return Std.isOfType(value, Bool) ? (cast value:Bool) : fallback;
    }

    static function finite(value:Dynamic, fallback:Float):Float
    {
        if (!Std.isOfType(value, Int) && !Std.isOfType(value, Float)) return fallback;
        var parsed:Float = Std.parseFloat(Std.string(value));
        return Math.isFinite(parsed) ? parsed : fallback;
    }

    public static function number(raw:Dynamic, key:String, fallback:Float, low:Float, high:Float):Float
        return Math.max(low, Math.min(high, finite(Reflect.field(raw, key), fallback)));

    public static function pair(raw:Dynamic, key:String, fallback:Array<Float>):Array<Float>
    {
        var value:Dynamic = Reflect.field(raw, key);
        if (!Std.isOfType(value, Array)) return fallback;
        var list:Array<Dynamic> = cast value;
        if (list.length != 2) return fallback;
        return [finite(list[0], fallback[0]), finite(list[1], fallback[1])];
    }

    static function color(raw:Dynamic, key:String, fallback:Int):Int
    {
        var value = string(raw, key, "");
        if (!(~/^#[0-9a-fA-F]{6}$/.match(value))) return fallback;
        var rgb = Std.parseInt("0x" + value.substr(1));
        return rgb == null ? fallback : (0xFF000000 | rgb);
    }
}

class GameOverPropProfile
{
    public var id:String = "";
    public var image:String = "";
    public var anchor:String = "player"; // player, gf, screen
    public var offset:Array<Float> = [0, 0];
    public var confirmOffset:Array<Float> = [0, 0];
    public var scale:Float = 1;
    public var animation:String = "";
    public var confirmAnimation:String = "";
    public var fps:Int = 24;
    public var loop:Bool = false;
    public var showFrame:Int = 0;
    public var hideOnFinish:Bool = false;
    public var behindCharacter:Bool = false;
    public var antialiasing:Bool = true;

    public function new() {}

    public static function parse(raw:Dynamic):GameOverPropProfile
    {
        if (!GameOverProfile.object(raw)) return null;
        var p = new GameOverPropProfile();
        p.id = GameOverProfile.string(raw, "id", "", false);
        p.image = GameOverProfile.string(raw, "image", "", false);
        if (p.id == "" || p.image == "") return null;
        var anchor = GameOverProfile.string(raw, "anchor", p.anchor);
        if (["player", "gf", "screen"].indexOf(anchor) >= 0) p.anchor = anchor;
        p.offset = GameOverProfile.pair(raw, "offset", p.offset);
        p.confirmOffset = GameOverProfile.pair(raw, "confirmOffset", p.confirmOffset);
        p.scale = GameOverProfile.number(raw, "scale", p.scale, 0.01, 20);
        p.animation = GameOverProfile.string(raw, "animation", p.animation);
        p.confirmAnimation = GameOverProfile.string(raw, "confirmAnimation", p.confirmAnimation);
        p.fps = Std.int(GameOverProfile.number(raw, "fps", p.fps, 1, 240));
        p.showFrame = Std.int(GameOverProfile.number(raw, "showFrame", p.showFrame, 0, 100000));
        p.loop = GameOverProfile.boolean(raw, "loop", p.loop);
        p.hideOnFinish = GameOverProfile.boolean(raw, "hideOnFinish", p.hideOnFinish);
        p.behindCharacter = GameOverProfile.boolean(raw, "behindCharacter", p.behindCharacter);
        p.antialiasing = GameOverProfile.boolean(raw, "antialiasing", p.antialiasing);
        return p;
    }
}
