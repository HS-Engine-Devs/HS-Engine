package states.editors.charting;

import game.Note;
import game.NoteSkin;
import flixel.FlxSprite;
import system.Song.SwagSong;
import openfl.display.BitmapData;
import openfl.geom.Rectangle;
import openfl.geom.Point;

/** Cache the engine's own note frames, without running gameplay Note.update(). */
class ChartNoteArt {
    var templates:Map<String, Note> = new Map();
    var holdTemplates:Map<String, Note> = new Map();
    var skinStage:String;
    var noteSkin:NoteSkin;
    // One small transparent-padded cap animation per skin/direction. Its frame
    // index encodes how much of the head-facing side has been consumed.
    var previewCapIndices:haxe.ds.ObjectMap<FlxSprite, Int> = new haxe.ds.ObjectMap();
    var previewCapSheets:Map<String, {sheet:FlxSprite, steps:Int}> = new Map();
    // Cached, seamless ribbon cross-sections from NOTE_assets.
    var ribbonTemplates:Map<String, FlxSprite> = new Map();

    var stepMs:Float;
    var scrollSpeed:Float;

    public function new(?stage:String, stepMs:Float = 150, scrollSpeed:Float = 1, ?skin:NoteSkin) {
        skinStage = stage;
        noteSkin = skin;
        this.stepMs = stepMs;
        this.scrollSpeed = scrollSpeed;
    }

    public static function resolveStage(song:SwagSong):String {
        var name = song.song == null ? "" : song.song.toLowerCase();
        if (name == "senpai" || name == "roses") return "school";
        if (name == "thorns") return "schoolEvil";
        return song.stage != null && song.stage != "" ? song.stage : "stage";
    }

    function templateFor(lane:Int, type:String):Note {
        lane = lane % 4;
        if (type == null) type = "";
        var key = lane + ":" + type;
        var template = templates.get(key);
        if (template == null) {
            try {
                template = new Note(0, lane, null, false, type, skinStage, null, null, noteSkin);
            } catch (e:Dynamic) {
                if (type == "") throw e;
                // Keep the chart's custom type, but show default art if its assets are missing.
                template = new Note(0, lane, null, false, "", skinStage, null, null, noteSkin);
            }
            templates.set(key, template);
        }
        return template;
    }

    function holdTemplate(lane:Int, type:String, end:Bool):Note {
        lane = lane % 4;
        var key = lane + ":" + type + ":" + end;
        var template = holdTemplates.get(key);
        if (template == null) {
            var head = templateFor(lane, type);
            // Creating a linked pair runs precisely the same body stretching
            // and end-cap setup as Note generation in PlayState.
            var body:Note = null;
            var cap:Note = null;
            try {
                body = new Note(stepMs, lane, head, true, head.noteType, skinStage, stepMs, scrollSpeed, noteSkin);
                cap = new Note(stepMs * 2, lane, body, true, head.noteType, skinStage, stepMs, scrollSpeed, noteSkin);
                if (body.animation.curAnim == null || cap.animation.curAnim == null)
                    throw "Missing sustain frames";
            } catch (e:Dynamic) {
                if (body != null) body.destroy();
                if (cap != null) cap.destroy();
                if (head.noteType == "") throw e;
                head = templateFor(lane, "");
                body = new Note(stepMs, lane, head, true, "", skinStage, stepMs, scrollSpeed, noteSkin);
                cap = new Note(stepMs * 2, lane, body, true, "", skinStage, stepMs, scrollSpeed, noteSkin);
            }
            holdTemplates.set(lane + ":" + type + ":false", body);
            holdTemplates.set(lane + ":" + type + ":true", cap);
            template = end ? cap : body;
        }
        return template;
    }

    public function preload(lane:Int, type:String, sustain:Bool = false):Void {
        templateFor(lane, type);
        if (sustain) {
            holdTemplate(lane, type, false);
            holdTemplate(lane, type, true);
        }
    }

    function nativeSprite(template:Note):FlxSprite {
        var sprite = new FlxSprite();
        sprite.frames = template.frames;
        sprite.frame = template.frame;
        sprite.antialiasing = template.antialiasing;
        sprite.flipY = template.flipY;
        sprite.scale.set(template.scale.x, template.scale.y);
        sprite.updateHitbox();
        sprite.offset.set(template.offset.x, template.offset.y);
        sprite.origin.set(template.origin.x, template.origin.y);
        sprite.width = template.width;
        sprite.height = template.height;
        sprite.scrollFactor.set();
        return sprite;
    }

    /** Game-sized head or actual hold graphics, with the original noteskin scale. */
    public function gameHead(lane:Int, type:String):FlxSprite {
        return nativeSprite(templateFor(lane, type));
    }

    public function gameHold(lane:Int, type:String, end:Bool):FlxSprite {
        var sprite = nativeSprite(holdTemplate(lane, type, end));
        sprite.alpha = 0.6;
        return sprite;
    }

    /** The default 51x44 atlas body has a translucent LAST row.
        Stretching its full height turns that single row into a dark band next
        to holdend. Repeat an interior row instead, preserving the original
        color, edges and alpha without stretching the terminal fade. */
    public function ribbonBody(lane:Int, type:String):FlxSprite {
        var sprite = gameHold(lane, type, false);
        var key = lane % 4 + ":" + type;
        if (!ribbonTemplates.exists(key)) {
            var template = holdTemplate(lane, type, false);
            var frame = template.frame;
            var region = frame.frame;
            var ribbon:FlxSprite = null;
            // Only the standard NOTE_assets ribbon has this specific layout.
            // Leave custom and pixel-art skins intact.
            if (noteSkin == null && type == "" && region.width == 51 && region.height == 44) {
                var bitmap:BitmapData = null;
                try {
                    var w = Std.int(region.width);
                    bitmap = new BitmapData(w, 4, true, 0);
                    var source = frame.parent.bitmap;
                    var row = new Rectangle(region.x, region.y + Math.floor(region.height / 2), w, 1);
                    for (y in 0...4) bitmap.copyPixels(source, row, new Point(0, y));
                    ribbon = new FlxSprite().loadGraphic(bitmap);
                } catch (e:Dynamic) {
                    if (bitmap != null) bitmap.dispose();
                    Logger.log("Chart preview: seamless ribbon fallback: " + e);
                }
            }
            ribbonTemplates.set(key, ribbon);
        }
        var ribbon = ribbonTemplates.get(key);
        if (ribbon != null) {
            var sx = sprite.scale.x;
            sprite.frames = ribbon.frames;
            sprite.frame = ribbon.frame;
            sprite.scale.set(sx, sx);
            sprite.updateHitbox();
        }
        return sprite;
    }

    /** Screen-size bounds independent of FlxObject hitbox and animation offsets. */
    public function previewCapHeight(lane:Int, type:String):Float {
        var template = holdTemplate(lane, type, true);
        return template.frame.frame.height * template.scale.y;
    }

    /** Bake actual alpha-cropped frames once, not FlxSprite.clipRect on a trimmed atlas.
        A cropped row remains transparent, preserving the cap shape and origin. */
    function capSheet(lane:Int, type:String):{sheet:FlxSprite, steps:Int} {
        var key = lane % 4 + ":" + type;
        if (previewCapSheets.exists(key)) return previewCapSheets.get(key);
        var template = holdTemplate(lane, type, true);
        var frame = template.frame;
        var region = frame.frame;
        var w = Std.int(region.width);
        var h = Std.int(region.height);
        var result:{sheet:FlxSprite, steps:Int} = null;
        // The supplied Sparrow atlas and the pixel skin use unrotated frames.
        // For custom/rotated/oversize skins, retain the original sprite fallback.
        if (type == "" && w > 0 && h > 0 && w <= 128 && h <= 128) {
            var steps = Std.int(Math.min(h, 64));
            var columns = 8;
            var rows = Math.ceil((steps + 1) / columns);
            var bitmap:BitmapData = null;
            try {
                bitmap = new BitmapData(w * columns, h * rows, true, 0);
                var source = frame.parent.bitmap;
                var src = new Rectangle();
                var dest = new Point();
                for (i in 0...(steps + 1)) {
                    var cut = Std.int(Math.round(i * h / steps));
                    if (cut >= h) continue;
                    src.setTo(region.x, region.y + cut, w, h - cut);
                    dest.setTo((i % columns) * w, Std.int(i / columns) * h + cut);
                    bitmap.copyPixels(source, src, dest);
                }
                var sheet = new FlxSprite().loadGraphic(bitmap, true, w, h);
                result = {sheet:sheet, steps:steps};
            } catch (e:Dynamic) {
                if (bitmap != null) bitmap.dispose();
                Logger.log("Chart preview: cap crop fallback: " + e);
            }
        }
        previewCapSheets.set(key, result);
        return result;
    }

    public function previewCap(lane:Int, type:String):FlxSprite {
        var sprite = gameHold(lane, type, true);
        var baked = capSheet(lane, type);
        if (baked != null) {
            var sx = sprite.scale.x;
            var sy = sprite.scale.y;
            sprite.frames = baked.sheet.frames;
            sprite.frame = baked.sheet.frames.frames[0];
            previewCapIndices.set(sprite, 0);
            sprite.scale.set(sx, sy);
            sprite.updateHitbox();
        }
        return sprite;
    }

    /** Center the untrimmed visible frame instead of the gameplay hitbox. */
    public static function centerPreviewHead(sprite:FlxSprite, x:Float, y:Float):Void {
        var frame = sprite.frame;
        sprite.origin.set(0, 0);
        sprite.offset.set(0, 0);
        sprite.setPosition(x - ChartHoldGeometry.centerOffset(frame.offset.x, frame.frame.width, sprite.scale.x),
            y - ChartHoldGeometry.centerOffset(frame.offset.y, frame.frame.height, sprite.scale.y));
    }

    /** Map the complete atlas rectangle to one vertical interval with a fixed lane center.
        Do not use clipRect: it can invalidate the UV rectangle of a cloned atlas frame. */
    static function placePreviewRect(sprite:FlxSprite, x:Float, top:Float, height:Float, flip:Bool):Void {
        var region = sprite.frame.frame;
        var trim = sprite.frame.offset;
        sprite.scale.y = Math.max(0.001, height) / Math.max(1, region.height);
        sprite.width = sprite.frameWidth * sprite.scale.x;
        sprite.height = sprite.frameHeight * sprite.scale.y;
        sprite.origin.set(0, 0);
        sprite.offset.set(0, 0);
        sprite.flipY = flip;
        // For flipped frames the trim starts on the opposite edge.
        var trimY = flip ? sprite.frameHeight - trim.y - region.height : trim.y;
        sprite.setPosition(x - (trim.x + region.width / 2) * sprite.scale.x, top - trimY * sprite.scale.y);
        sprite.visible = height > 0;
    }

    public function previewBody(sprite:FlxSprite, x:Float, receptorY:Float, from:Float, to:Float, down:Bool):Void {
        var top = ChartHoldGeometry.top(receptorY, from, to, down);
        placePreviewRect(sprite, x, top, Math.max(0, to - from), false);
    }

    public function previewEnd(sprite:FlxSprite, lane:Int, type:String, x:Float, receptorY:Float,
        from:Float, to:Float, visibleFrom:Float, down:Bool):Void {
        var height = to - from;
        if (height <= 0 || visibleFrom >= to) {
            sprite.visible = false;
            return;
        }
        var baked = capSheet(lane, type);
        if (baked != null) {
            // Floor keeps the clip within one source row of the receptor plane
            // for the supplied 64px cap.
            var index = ChartHoldGeometry.cropIndex(from, to, visibleFrom, baked.steps);
            if (previewCapIndices.get(sprite) != index) {
                sprite.frame = baked.sheet.frames.frames[index];
                previewCapIndices.set(sprite, index);
            }
            placePreviewRect(sprite, x, ChartHoldGeometry.top(receptorY, from, to, down), height, down);
        } else {
            // Fallback for nonstandard skins: keep the endpoint fixed and shorten
            // the visible cap instead of mutating the shared atlas UV coordinates.
            placePreviewRect(sprite, x, ChartHoldGeometry.top(receptorY, visibleFrom, to, down), to - visibleFrom, down);
        }
    }

    /** Atlas sustain art aligned by actual trimmed frame bounds, not its hitbox. */
    function placeEditorFrame(sprite:FlxSprite, centerX:Float, top:Float, height:Float, ratio:Float):Void {
        var region = sprite.frame.frame;
        var trim = sprite.frame.offset;
        sprite.scale.set(sprite.scale.x * ratio, Math.max(0.001, height) / Math.max(1, region.height));
        sprite.updateHitbox();
        sprite.origin.set(0, 0);
        sprite.offset.set(0, 0);
        sprite.setPosition(centerX - (trim.x + region.width / 2) * sprite.scale.x, top - trim.y * sprite.scale.y);
        sprite.flipY = false;
        sprite.scrollFactor.set(1, 1);
        sprite.active = false;
        sprite.visible = height > 0;
    }

    public function editorHold(lane:Int, type:String, head:FlxSprite, centerX:Float, startY:Float,
        length:Float, selected:Bool):{body:FlxSprite, cap:FlxSprite} {
        var nativeHead = templateFor(lane, type);
        var ratio = head.scale.x / nativeHead.scale.x;
        var body = ribbonBody(lane, type);
        var cap = gameHold(lane, type, true);
        // Keep the cap's original aspect ratio unless the entire hold is shorter.
        var capHeight = Math.min(length, cap.frame.frame.height * cap.scale.y * ratio);
        var bodyHeight = Math.max(0, length - capHeight);
        placeEditorFrame(body, centerX, startY, bodyHeight, ratio);
        placeEditorFrame(cap, centerX, startY + bodyHeight, capHeight, ratio);
        body.alpha = cap.alpha = selected ? 0.92 : 0.8;
        return {body:body, cap:cap};
    }

    public function isIgnored(lane:Int, type:String):Bool {
        return templateFor(lane, type).ignoreNote;
    }

    public function arrow(lane:Int, type:String, size:Int):FlxSprite {
        var template = templateFor(lane, type);
        var sprite = nativeSprite(template);
        sprite.setGraphicSize(size, size);
        sprite.updateHitbox();
        // Editor sprites live in scrolling world space, unlike preview sprites.
        sprite.scrollFactor.set(1, 1);
        return sprite;
    }

    public function destroy():Void {
        for (entry in previewCapSheets) if (entry != null) entry.sheet.destroy();
        previewCapSheets.clear();
        previewCapIndices.clear();
        for (ribbon in ribbonTemplates) if (ribbon != null) ribbon.destroy();
        ribbonTemplates.clear();
        for (template in holdTemplates) template.destroy();
        holdTemplates.clear();
        for (template in templates) template.destroy();
        templates.clear();
    }
}
