package game;

import flixel.graphics.frames.FlxAtlasFrames;
import flixel.graphics.frames.FlxFrame;
import game.Alphabet.AlphaCharacter;

using StringTools;

/**
 * An Alphabet for frequently changing option values. The shared atlas and
 * pooled AlphaCharacters avoid rebuilding the sprites/animations on each tick.
 */
class OptionValueAlphabet extends Alphabet
{
    var atlas:FlxAtlasFrames;
    var glyphFrames:Map<String, FlxFrame>;
    var maxWidth:Float;
    var maxHeight:Float;
    public var contentWidth(default, null):Float = 0;
    public var contentHeight(default, null):Float = 0;

    public static function buildGlyphMap(atlas:FlxAtlasFrames, bold:Bool = false):Map<String, FlxFrame>
    {
        var result:Map<String, FlxFrame> = new Map();
        var characters = AlphaCharacter.alphabet + AlphaCharacter.alphabet.toUpperCase()
            + AlphaCharacter.numbers + AlphaCharacter.symbols;
        for (char in characters.split("")) {
            var prefix = bold && AlphaCharacter.alphabet.indexOf(char.toLowerCase()) >= 0
                ? char.toUpperCase() + " bold" : AlphaCharacter.glyphPrefix(char);
            var first:FlxFrame = null;
            for (frame in atlas.frames) {
                if (frame.name == null || !frame.name.startsWith(prefix)) continue;
                if (first == null || Reflect.compare(frame.name, first.name) < 0) first = frame;
            }
            if (first != null) result.set(char, first);
        }
        return result;
    }

    public function new(atlas:FlxAtlasFrames, glyphFrames:Map<String, FlxFrame>,
        value:String, reserve:Int, maxWidth:Float, maxHeight:Float = 72)
    {
        super(0, 0, "", false, false);
        this.atlas = atlas;
        this.glyphFrames = glyphFrames;
        this.maxWidth = maxWidth;
        this.maxHeight = Math.max(1, maxHeight);
        for (i in 0...reserve) addSlot();
        changeText(value);
    }

    function addSlot():AlphaCharacter
    {
        var slot = new AlphaCharacter(0, 0, 90, atlas);
        slot.active = false;
        slot.visible = false;
        slot.exists = false;
        add(slot);
        lettersArray.push(slot);
        return slot;
    }

    override public function changeText(newText:String)
    {
        if (text == newText) return;
        text = newText;
        var rawWidth:Float = 0;
        var rawHeight:Float = 0;
        var needed:Int = 0;

        for (i in 0...newText.length) {
            var char = newText.charAt(i);
            if (char == " ") {
                rawWidth += 40;
                continue;
            }
            var glyph = glyphFrames.get(char);
            if (glyph == null) continue;
            rawWidth += glyph.sourceSize.x;
            rawHeight = Math.max(rawHeight, glyph.sourceSize.y);
            needed++;
        }

        // Grow only if an unusually long custom value exceeds the reserved slots.
        while (lettersArray.length < needed) addSlot();
        var fit = rawWidth > 0 ? Math.min(1, maxWidth / rawWidth) : 1;
        if (rawHeight > maxHeight) fit = Math.min(fit, maxHeight / rawHeight);
        contentWidth = rawWidth * fit;
        contentHeight = rawHeight * fit;

        var cursor:Float = 0;
        var used:Int = 0;
        for (i in 0...newText.length) {
            var char = newText.charAt(i);
            if (char == " ") {
                cursor += 40 * fit;
                continue;
            }
            var glyph = glyphFrames.get(char);
            if (glyph == null) continue;
            var slot = lettersArray[used++];
            slot.exists = true;
            slot.visible = true;
            var geometryChanged = slot.frame != glyph || slot.scale.x != fit;
            if (slot.frame != glyph) slot.frame = glyph;
            if (geometryChanged) {
                slot.scale.set(fit, fit);
                slot.updateHitbox();
            }
            slot.setPosition(x + cursor, y + contentHeight - slot.height);
            slot.color = color;
            slot.alpha = alpha;
            cursor += glyph.sourceSize.x * fit;
        }
        for (i in used...lettersArray.length) {
            var slot = lettersArray[i];
            slot.visible = false;
            slot.exists = false;
        }
    }
}
