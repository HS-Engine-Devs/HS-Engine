package system;

import flixel.FlxSprite;
import system.StageDocument.StageAnimation;
import system.StageDocument.StageObject;
import system.StageDocument.StageData;

// Keep the public types used by existing engine code.
typedef AnimStuff = StageAnimation;
typedef ObjectData = StageObject;
typedef StageJson = StageData;

class Stage {
    public var valid(default,null):Bool = false;
    public static var stageZoom:Float = 0.9;
    public static var bfPos:Array<Float> = [770,100];
    public static var gfPos:Array<Float> = [400,130];
    public static var dadPos:Array<Float> = [100,100];
    public static var objectMap:Map<String,FlxSprite> = new Map();

    public static function reset():Void {
        stageZoom = 0.9;
        bfPos = [770,100];
        gfPos = [400,130];
        dadPos = [100,100];
        objectMap = new Map();
    }

    /** The editor uses exactly the same asset resolution and animation setup. */
    public static function createSprite(data:ObjectData):FlxSprite {
        var sprite = new FlxSprite();
        try {
            if (data.image == null || data.image == "") throw "Missing image path";
            if (data.animation != null && data.animation.length > 0) {
                sprite.frames = Paths.getSparrowAtlas(data.image);
                if (sprite.frames == null || sprite.frames.frames.length == 0) throw "Empty Sparrow atlas";
                var first:String = null;
                for (a in data.animation) {
                    if (a.indices != null && a.indices.length > 0)
                        sprite.animation.addByIndices(a.anim,a.name,a.indices,"",a.fps,a.loop);
                    else sprite.animation.addByPrefix(a.anim,a.name,a.fps,a.loop);
                    var registered = sprite.animation.getByName(a.anim);
                    if (registered == null || registered.frames.length == 0)
                        throw "No atlas frames for " + a.anim + " (" + a.name + ")";
                    if (first == null) first = a.anim;
                }
                var start = data.startAnimation != null && sprite.animation.getByName(data.startAnimation) != null
                    ? data.startAnimation : first;
                if (start != null) sprite.animation.play(start,true);
            } else {
                var graphic:Dynamic = Paths.image(data.image);
                if (Std.isOfType(graphic,String) && !openfl.utils.Assets.exists(cast graphic,openfl.utils.AssetType.IMAGE))
                    throw "Missing PNG: " + data.image;
                sprite.loadGraphic(graphic);
                if (sprite.frames == null || sprite.frames.frames.length == 0) throw "Missing texture";
            }
            applyTransform(sprite,data);
            return sprite;
        } catch (e:Dynamic) {
            sprite.destroy();
            throw e;
        }
    }

    public static function applyTransform(sprite:FlxSprite,data:ObjectData):Void {
        sprite.scale.set(data.scaleX == null ? data.scale : data.scaleX,
            data.scaleY == null ? data.scale : data.scaleY);
        // Legacy stages used the original (unscaled) hitbox and centered scaling.
        // Do not move an existing script's getObject(...).x/y coordinates.
        if (data.positionMode=="topLeft") sprite.updateHitbox();
        sprite.setPosition(data.position[0],data.position[1]);
        sprite.scrollFactor.set(data.scrollFactorX == null ? data.scrollFactor : data.scrollFactorX,
            data.scrollFactorY == null ? data.scrollFactor : data.scrollFactorY);
        sprite.antialiasing = data.antialiasing;
        sprite.alpha = data.alpha;
        sprite.angle = data.angle == null ? 0 : data.angle;
        sprite.flipX = data.flipX == true;
        sprite.flipY = data.flipY == true;
        sprite.visible = data.visible != false;
    }

    public function new(jsonData:String) {
        reset();
        var data:StageJson;
        try {
            data = StageDocument.parse(jsonData);
        } catch (e:Dynamic) {
            Logger.error("Invalid stage JSON: " + e);
            return;
        }
        var count = 0;
        for (i in 0...data.objects.length) {
            var item = data.objects[i];
            try {
                var sprite = createSprite(item);
                sprite.ID = i;
                if (item.layer == 1) PlayState.instance.foreground.add(sprite);
                else PlayState.instance.add(sprite);
                if (objectMap.exists(item.name))
                    Logger.warn("Duplicate stage object ID: " + item.name + " (last object wins)");
                objectMap.set(item.name,sprite);
                count++;
            } catch (e:Dynamic) {
                Logger.warn("Skipping stage object " + item.name + ": " + e);
            }
        }
        bfPos = data.bfPosition;
        gfPos = data.gfPosition;
        dadPos = data.dadPosition;
        stageZoom = data.defaultCamZoom;
        valid = true;
        Logger.info("Stage loaded: " + count + "/" + data.objects.length + " objects, zoom=" + stageZoom);
    }
}
