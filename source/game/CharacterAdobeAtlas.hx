package game;

import flixel.FlxG;
import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.graphics.frames.FlxFrame;
import flixel.graphics.frames.FlxFrame.FlxFrameAngle;
import flixel.math.FlxMatrix;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import haxe.Json;
import openfl.display.BitmapData;
import openfl.geom.ColorTransform;
import openfl.utils.Assets;
import game.AdobeAtlasLayout.AdobeBounds;
import game.AdobeAtlasTimeline.AdobeLimb;

using StringTools;

private typedef AdobePose = { var clip:String; var frame:Int; }

/** Character-specific 2D atlas renderer. No FlxAnimate instance is created:
    standard Character animation drives cached lists of existing atlas parts.
    Each part is batched directly into the owner's camera. */
class CharacterAdobeAtlas {
    public var driverFrames(default, null):FlxAtlasFrames;
    public var sourceRoot(default, null):String;
    public var logicalWidth(default, null):Float = 1;
    public var logicalHeight(default, null):Float = 1;
    public var renderError(default, null):String;

    var layout:AdobeAtlasLayout;
    var timeline:AdobeAtlasTimeline;
    var atlasBounds:AdobeBounds;
    var poses:Array<AdobePose> = [];
    var ranges:Map<String, Array<Int>> = new Map();
    var symbolBoundsByClip:Map<String, AdobeBounds> = new Map();
    var cachedPoses:Map<Int, Array<AdobeLimb>> = new Map();
    var sprites:Map<String, FlxFrame> = new Map();
    var sheets:Array<FlxGraphic> = [];
    var blitFrames:Map<String, BitmapData> = new Map();
    var worldMatrix = new FlxMatrix();
    var partMatrix = new FlxMatrix();
    var drawMatrix = new FlxMatrix();
    var screen = FlxPoint.get();
    var tint = new ColorTransform();
    var neutralTint = new ColorTransform();
    var atlasTint:shaders.AdobeTintShader;
    var lastTintColor:Int = -1;
    var lastTintAlpha:Float = -1;
    var destroyed = false;
    var failed = false;

    public static function report(message:String):Void {
        try { Logger.log(message); } catch (e:Dynamic) { trace(message); }
    }

    public function new(root:String, ?size:Array<Float>) {
        sourceRoot = root;
        try {
            report("Adobe atlas: reading " + root);
            var document = Json.parse(CharacterAtlasSource.read(root + "/Animation.json"));
            var names = CharacterAtlasSource.children(root);
            // Asset-library manifests may not list directories directly.
            var foundMap = false;
            for (name in names) if (name.toLowerCase().startsWith("spritemap") && name.toLowerCase().endsWith(".json"))
                foundMap = true;
            if (!foundMap) for (i in 0...128) {
                var name = "spritemap" + (i == 0 ? "" : Std.string(i)) + ".json";
                if (CharacterAtlasSource.exists(root + "/" + name) && names.indexOf(name) < 0) names.push(name);
            }
            names.sort(function(a,b) return Reflect.compare(a,b));
            var maps:Array<Dynamic> = [];
            for (name in names) {
                var lower = name.toLowerCase();
                if (!lower.startsWith("spritemap") || !lower.endsWith(".json")) continue;
                var map = Json.parse(CharacterAtlasSource.read(root + "/" + name));
                maps.push(map);
                loadSheet(root, name, map);
            }
            if (maps.length == 0 || !sprites.keys().hasNext()) throw "No spritemap JSON/PNG found";

            layout = new AdobeAtlasLayout(document, maps);
            var rootLength = AdobeAtlasLayout.timelineLength(layout.root);
            if (rootLength <= 0) throw "Empty Adobe timeline";
            timeline = new AdobeAtlasTimeline(layout);
            atlasBounds = layout.timelineBounds(layout.root);
            if (atlasBounds == null) throw "Adobe timeline contains no drawable sprite bounds";
            logicalWidth = Math.max(1, atlasBounds.right-atlasBounds.left);
            logicalHeight = Math.max(1, atlasBounds.bottom-atlasBounds.top);
            if (size != null && size.length >= 2 && size[0] > 0 && size[1] > 0
                && Math.isFinite(size[0]) && Math.isFinite(size[1])) {
                logicalWidth = size[0];
                logicalHeight = size[1];
            }

            // Use one real logical-size blank surface, rather than a 1px
            // texture with synthetic oversized frame dimensions.
            var w = Std.int(Math.ceil(logicalWidth));
            var h = Std.int(Math.ceil(logicalHeight));
            if (w <= 0 || h <= 0 || w > 4096 || h > 4096 || w*h > 16777216)
                throw "Invalid character bounds " + w + " x " + h + " (set atlasSize if necessary)";
            var blank = FlxGraphic.fromBitmapData(new BitmapData(w,h,true,0),true);
            driverFrames = new FlxAtlasFrames(blank);
            var main:Array<Int> = [];
            for (i in 0...rootLength) main.push(addPose("",i,"__timeline__",i));
            ranges.set("timeline",main);
            var labels = AdobeAtlasLayout.labelRanges(layout.root,rootLength);
            for (name in labels.keys()) {
                var r = labels.get(name);
                if (!ranges.exists(name)) ranges.set(name,main.slice(r.start,r.end));
            }

            var symbols = [for (name in layout.symbols.keys()) name];
            symbols.sort(function(a,b) return Reflect.compare(a,b));
            for (name in symbols) {
                var length = AdobeAtlasLayout.timelineLength(layout.symbols.get(name));
                if (length <= 0) continue;
                var clip = "__symbol" + poses.length;
                var ids:Array<Int> = [];
                symbolBoundsByClip.set(name,layout.symbolBounds(name));
                for (i in 0...length) ids.push(addPose(name,i,clip,i));
                ranges.set("symbol:"+name,ids);
                if (!ranges.exists(name)) ranges.set(name,ids);
            }
            // Validate initial pose before returning to gameplay/editor.
            getPose(0);
            report("Adobe atlas: ready " + root + " / " + rootLength + " timeline frames / " + w + "x" + h);
        } catch (e:Dynamic) {
            var message = "Error loading Adobe atlas " + root + ": " + Std.string(e);
            report(message + "\n" + haxe.CallStack.toString(haxe.CallStack.exceptionStack()));
            var driver = driverFrames == null ? null : driverFrames.parent;
            destroy();
            if (driver != null) FlxG.bitmap.remove(driver);
            throw message;
        }
    }

    static inline function field(value:Dynamic,names:Array<String>):Dynamic
        return AdobeAtlasLayout.field(value,names);

    static function intField(value:Dynamic,names:Array<String>,fallback:Int):Int
        return Std.int(AdobeAtlasTimeline.number(field(value,names),fallback));

    static function loadBitmap(path:String,expectedW:Int,expectedH:Int):BitmapData {
        if (!CharacterAtlasSource.exists(path)) throw "Missing atlas texture: " + path;
        var bitmap:BitmapData = null;
        #if sys
        if (ModPaths.exists(path)) {
            var bytes = ModPaths.readBytes(path);
            // Validate decode size and format before passing bytes to OpenFL.
            if (bytes.length < 24 || bytes.get(0) != 137 || bytes.get(1) != 80
                || bytes.get(2) != 78 || bytes.get(3) != 71)
                throw "Expected an original PNG at " + path;
            var w = (bytes.get(16)<<24)|(bytes.get(17)<<16)|(bytes.get(18)<<8)|bytes.get(19);
            var h = (bytes.get(20)<<24)|(bytes.get(21)<<16)|(bytes.get(22)<<8)|bytes.get(23);
            if (w <= 0 || h <= 0 || w > 8192 || h > 8192 || w*1.0*h > 33554432
                || (expectedW > 0 && expectedW != w) || (expectedH > 0 && expectedH != h))
                throw "Atlas PNG size " + w + "x" + h + " does not match spritemap " + expectedW + "x" + expectedH;
            bitmap = BitmapData.fromBytes(bytes);
        } else
        #end
        {
            var asset = Assets.getBitmapData(path);
            if (asset != null) bitmap = asset.clone();
        }
        if (bitmap == null) throw "Cannot decode " + path;
        if ((expectedW > 0 && bitmap.width != expectedW) || (expectedH > 0 && bitmap.height != expectedH)
            || bitmap.width > 8192 || bitmap.height > 8192 || bitmap.width*1.0*bitmap.height > 33554432) {
            var msg = "Atlas texture size mismatch " + bitmap.width + "x" + bitmap.height + " vs " + expectedW + "x" + expectedH;
            bitmap.dispose();
            throw msg;
        }
        return bitmap;
    }

    function loadSheet(root:String,name:String,map:Dynamic):Void {
        var meta = field(map,["meta","META"]);
        var size = field(meta,["size","SIZE"]);
        var file = field(meta,["image","IMAGE"]);
        var image = file == null ? name.substr(0,name.length-5)+".png" : Std.string(file);
        if (image.indexOf("/") >= 0 || image.indexOf("\\") >= 0 || image.indexOf("..") >= 0)
            throw "Invalid spritemap image filename";
        report("Adobe atlas: validating " + image);
        var bitmap = loadBitmap(root+"/"+image,intField(size,["w","width"],0),intField(size,["h","height"],0));
        var graphic = FlxGraphic.fromBitmapData(bitmap,true);
        graphic.persist = true;
        sheets.push(graphic);
        var sheet = new FlxAtlasFrames(graphic);
        for (item in AdobeAtlasLayout.array(field(field(map,["ATLAS","atlas"]),["SPRITES","sprites"]))) {
            var entry = field(item,["SPRITE","sprite"]);
            if (entry == null) entry = item;
            var key = field(entry,["name","N"]);
            if (key == null) continue;
            var x = intField(entry,["x"],-1);
            var y = intField(entry,["y"],-1);
            var w = intField(entry,["w","width"],0);
            var h = intField(entry,["h","height"],0);
            if (x < 0 || y < 0 || w <= 0 || h <= 0 || x+w > bitmap.width || y+h > bitmap.height)
                throw "Spritemap rectangle outside PNG: " + key;
            var rotated = field(entry,["rotated"]) == true;
            var id = Std.string(key);
            if (sprites.exists(id)) throw "Duplicate sprite in Adobe atlas: " + id;
            sprites.set(id,sheet.addAtlasFrame(FlxRect.get(x,y,w,h),
                FlxPoint.get(rotated?h:w,rotated?w:h),FlxPoint.get(),id,
                rotated?FlxFrameAngle.ANGLE_90:FlxFrameAngle.ANGLE_0));
        }
    }

    function addPose(clip:String,frame:Int,prefix:String,local:Int):Int {
        var index = poses.length;
        if (index >= 150000) throw "Adobe atlas has too many frame references";
        var w = Math.ceil(logicalWidth);
        var h = Math.ceil(logicalHeight);
        driverFrames.addAtlasFrame(FlxRect.get(0,0,w,h),FlxPoint.get(w,h),
            FlxPoint.get(),prefix+StringTools.lpad(Std.string(local),"0",6));
        poses.push({clip:clip,frame:frame});
        return index;
    }

    function getPose(slot:Int):Array<AdobeLimb> {
        var cached = cachedPoses.get(slot);
        if (cached != null) return cached;
        var pose = poses[slot];
        var limbs = timeline.pose(pose.clip,pose.frame);
        for (limb in limbs) if (!sprites.exists(limb.sprite))
            throw "Unknown atlas sprite: " + limb.sprite;
        cachedPoses.set(slot,limbs);
        return limbs;
    }

    public function frameCount(name:String):Int {
        var range = ranges.get(name);
        return range == null ? 0 : range.length;
    }

    public function animationFrames(name:String,indices:Array<Int>):Array<Int> {
        var range = ranges.get(name);
        if (range == null || range.length == 0) return [];
        if (indices == null || indices.length == 0) return range.copy();
        var result:Array<Int> = [];
        for (index in indices) {
            if (index < 0 || index >= range.length) return [];
            result.push(range[index]);
        }
        return result;
    }

    public function availableNames():Array<String> {
        var names = [for (name in ranges.keys()) name];
        names.sort(function(a,b) return Reflect.compare(a,b));
        return names;
    }

    /** Use the exact same transform for rendering and framing. */
    function prepareWorldMatrix(owner:FlxSprite,bounds:AdobeBounds,x:Float,y:Float):Void {
        worldMatrix.identity();
        worldMatrix.translate(-bounds.left,-bounds.top);
        if (owner.flipX) { worldMatrix.scale(-1,1); worldMatrix.translate(logicalWidth,0); }
        if (owner.flipY) { worldMatrix.scale(1,-1); worldMatrix.translate(0,logicalHeight); }
        worldMatrix.translate(-owner.origin.x,-owner.origin.y);
        worldMatrix.scale(owner.scale.x,owner.scale.y);
        if (owner.angle != 0) worldMatrix.rotate(owner.angle*Math.PI/180);
        worldMatrix.translate(x-owner.offset.x+owner.origin.x,y-owner.offset.y+owner.origin.y);
    }

    /** Actual drawable bounds of a pose, without the transparent driver or
        unrelated animations. Used once for a stable, wide stage camera. */
    public function poseWorldBounds(owner:FlxSprite,slot:Int,out:FlxRect):Bool {
        if (destroyed || failed || slot < 0 || slot >= poses.length) return false;
        try {
            var pose = poses[slot];
            var bounds = pose.clip == "" ? atlasBounds : symbolBoundsByClip.get(pose.clip);
            if (bounds == null) bounds = atlasBounds;
            prepareWorldMatrix(owner,bounds,owner.x,owner.y);
            var left = Math.POSITIVE_INFINITY;
            var top = Math.POSITIVE_INFINITY;
            var right = Math.NEGATIVE_INFINITY;
            var bottom = Math.NEGATIVE_INFINITY;
            for (limb in getPose(slot)) {
                var frame = sprites.get(limb.sprite);
                if (frame == null) continue;
                var m = limb.matrix;
                for (i in 0...4) {
                    var x:Float = i % 2 == 0 ? 0 : frame.sourceSize.x;
                    var y:Float = i < 2 ? 0 : frame.sourceSize.y;
                    var tx = m.a*x + m.c*y + m.tx;
                    var ty = m.b*x + m.d*y + m.ty;
                    var wx = worldMatrix.a*tx + worldMatrix.c*ty + worldMatrix.tx;
                    var wy = worldMatrix.b*tx + worldMatrix.d*ty + worldMatrix.ty;
                    left = Math.min(left,wx); right = Math.max(right,wx);
                    top = Math.min(top,wy); bottom = Math.max(bottom,wy);
                }
            }
            if (!Math.isFinite(left) || !Math.isFinite(top) || right <= left || bottom <= top) return false;
            out.set(left,top,right-left,bottom-top);
            return true;
        } catch (_:Dynamic) { return false; }
    }

    public function renderPose(owner:FlxSprite,slot:Int):Void {
        if (destroyed || failed || slot < 0 || slot >= poses.length || !owner.visible || owner.alpha <= 0) return;
        try {
            var pose = poses[slot];
            var bounds = pose.clip == "" ? atlasBounds : symbolBoundsByClip.get(pose.clip);
            if (bounds == null) bounds = atlasBounds;
            var limbs = getPose(slot);
            var color:Int = owner.color;
            tint.redMultiplier = ((color>>16)&255)/255;
            tint.greenMultiplier = ((color>>8)&255)/255;
            tint.blueMultiplier = (color&255)/255;
            tint.alphaMultiplier = owner.alpha;
            // Match normal FlxSprite camera routing. Never render an unassigned
            // character into HUD/overlay cameras just because they exist.
            var cameras = owner.cameras == null ? FlxCamera.defaultCameras : owner.cameras;
            if (cameras == null) cameras = [FlxG.camera];
            var shader = owner.shader;
            var transform = tint;
            // Direct atlas batching can lose the RGB color transform on the
            // tile renderer. Use an explicit per-atlas tint without doubling it.
            if (!FlxG.renderBlit && shader == null && ((color & 0xFFFFFF) != 0xFFFFFF || owner.alpha != 1)) {
                if (atlasTint == null) atlasTint = new shaders.AdobeTintShader();
                if (color != lastTintColor || owner.alpha != lastTintAlpha) {
                    atlasTint.setTint(tint.redMultiplier,tint.greenMultiplier,tint.blueMultiplier,owner.alpha);
                    lastTintColor = color;
                    lastTintAlpha = owner.alpha;
                }
                shader = atlasTint;
                transform = neutralTint;
            }
            for (camera in cameras) {
                if (camera == null || !camera.visible || !camera.exists) continue;
                owner.getScreenPosition(screen,camera);
                prepareWorldMatrix(owner,bounds,screen.x,screen.y);
                for (limb in limbs) {
                    var frame = sprites.get(limb.sprite);
                    var m = limb.matrix;
                    partMatrix.setTo(m.a,m.b,m.c,m.d,m.tx,m.ty);
                    drawMatrix.identity();
                    var pixels:BitmapData = null;
                    if (FlxG.renderBlit) {
                        pixels = blitFrames.get(limb.sprite);
                        if (pixels == null) {
                            pixels = frame.paint();
                            blitFrames.set(limb.sprite,pixels);
                        }
                    } else frame.prepareMatrix(drawMatrix);
                    drawMatrix.concat(partMatrix);
                    drawMatrix.concat(worldMatrix);
                    camera.drawPixels(frame,pixels,drawMatrix,transform,owner.blend,owner.antialiasing,shader);
                }
            }
        } catch (e:Dynamic) {
            failed = true;
            renderError = "Adobe atlas draw failed at frame " + slot + ": " + Std.string(e);
            report("Error " + sourceRoot + ": " + renderError
                + "\n" + haxe.CallStack.toString(haxe.CallStack.exceptionStack()));
        }
    }

    public function destroy():Void {
        if (destroyed) return;
        destroyed = true;
        cachedPoses = new Map();
        for (bitmap in blitFrames) if (bitmap != null) bitmap.dispose();
        blitFrames = new Map();
        sprites = new Map();
        for (sheet in sheets) if (sheet != null) {
            sheet.persist = false;
            FlxG.bitmap.remove(sheet);
        }
        sheets = [];
        screen.put();
        // driverFrames is owned by Character and can still be shared with ghost.
    }
}
