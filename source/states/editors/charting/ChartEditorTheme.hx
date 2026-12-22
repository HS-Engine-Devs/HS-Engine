package states.editors.charting;

import flixel.FlxSprite;
import flixel.addons.ui.FlxInputText;
import flixel.addons.ui.FlxUIButton;
import flixel.addons.ui.FlxUICheckBox;
import flixel.addons.ui.FlxUIDropDownMenu;
import flixel.addons.ui.FlxUIDropDownMenu.FlxUIDropDownHeader;
import flixel.addons.ui.FlxUIInputText;
import flixel.addons.ui.FlxUINumericStepper;
import flixel.addons.ui.FlxUITabMenu;
import flixel.math.FlxPoint;
import flixel.text.FlxText;
import flixel.ui.FlxButton;
import openfl.display.BitmapData;
import openfl.geom.Rectangle;

/** Self-contained pixel UI skin; assets are generated at runtime. */
class ChartEditorTheme
{
    public static inline var BG:Int = 0xFF0B111B;
    public static inline var PANEL:Int = 0xFF131D2B;
    public static inline var SURFACE:Int = 0xFF1E2B3D;
    public static inline var BORDER:Int = 0xFF30445B;
    public static inline var TEXT:Int = 0xFFE7F1F8;
    public static inline var MUTED:Int = 0xFF98ACC2;
    public static inline var ACCENT:Int = 0xFF59DEC9;
    public static inline var PURPLE:Int = 0xFFC19CF9;
    public static inline var DANGER:Int = 0xFFF191A0;
    public static inline var EVENT:Int = 0xFFE6B873;

    public static inline function font():String {
        return Paths.font("vcr.ttf");
    }

    public static function text(x:Float, y:Float, width:Float, value:String, size:Int = 14, color:Int = TEXT, align:String = "left"):FlxText {
        var label = new FlxText(x, y, width, value, size);
        label.setFormat(font(), size, color, align);
        return label;
    }

    public static function heading(x:Float, y:Float, width:Float, value:String):FlxText {
        return text(x, y, width, value, 19, TEXT);
    }

    public static function caption(x:Float, y:Float, width:Float, value:String):FlxText {
        return text(x, y, width, value, 12, MUTED);
    }

    public static function box(x:Float, y:Float, w:Int, h:Int, fill:Int = PANEL, edge:Int = BORDER):FlxSprite {
        var sprite = new FlxSprite(x, y).makeGraphic(w, h, fill, true);
        if (edge != 0) outline(sprite.pixels, 0, 0, w, h, edge);
        sprite.dirty = true;
        return sprite;
    }

    static function outline(bitmap:BitmapData, x:Int, y:Int, w:Int, h:Int, color:Int):Void {
        bitmap.fillRect(new Rectangle(x, y, w, 1), color);
        bitmap.fillRect(new Rectangle(x, y + h - 1, w, 1), color);
        bitmap.fillRect(new Rectangle(x, y, 1, h), color);
        bitmap.fillRect(new Rectangle(x + w - 1, y, 1, h), color);
    }

    /** Vertically stacked idle, hover and pressed states, with optional selected states. */
    static function buttonBitmap(w:Int, h:Int, kind:String, toggle:Bool = false):BitmapData {
        var fills:Array<Int> = [SURFACE, 0xFF2C4154, 0xFF162534];
        var edge:Int = BORDER;
        if (kind == "primary") {
            fills = [0xFF176B69, 0xFF228D83, 0xFF124E50];
            edge = ACCENT;
        } else if (kind == "danger") {
            fills = [0xFF4A2938, 0xFF683545, 0xFF38222C];
            edge = 0xFFAA586D;
        } else if (kind == "tab") {
            fills = [PANEL, SURFACE, BG];
        }
        if (toggle) {
            fills.push(0xFF244C4E);
            fills.push(0xFF315F5C);
            fills.push(0xFF1B3B40);
        }
        var bitmap = new BitmapData(w, h * fills.length, true, 0);
        for (i in 0...fills.length) {
            var top = i * h;
            bitmap.fillRect(new Rectangle(0, top, w, h), fills[i]);
            outline(bitmap, 0, top, w, h, i >= 3 ? ACCENT : edge);
            if (i >= 3 || kind == "primary")
                bitmap.fillRect(new Rectangle(2, top + h - 3, w - 4, 2), ACCENT);
        }
        return bitmap;
    }

    static function positionLabel(label:FlxText, offsets:Array<FlxPoint>, w:Int, h:Int, size:Int, align:String):Void {
        if (label == null) return;
        label.fieldWidth = align == "left" ? Math.max(2, w - 14) : w;
        label.setFormat(font(), size, TEXT, align);
        label.wordWrap = false;
        for (i in 0...offsets.length)
            offsets[i].set(align == "left" ? 7 : 0, Math.floor((h - label.height) * 0.5) + (i == 2 ? 1 : 0));
    }

    public static function button(x:Float, y:Float, w:Int, h:Int, label:String, callback:Void->Void, kind:String = "normal", size:Int = 13):FlxButton {
        var b = new FlxButton(x, y, label, callback);
        b.loadGraphic(buttonBitmap(w, h, kind), true, w, h);
        b.animation.add("normal", [0], 0, false);
        b.animation.add("highlight", [1], 0, false);
        b.animation.add("pressed", [2], 0, false);
        b.animation.play("normal");
        positionLabel(b.label, b.labelOffsets, w, h, size, "center");
        for (i in 0...b.labelAlphas.length) b.labelAlphas[i] = 1;
        b.scrollFactor.set();
        return b;
    }

    public static function skinUIBtn(b:FlxUIButton, kind:String = "normal", align:String = "center", size:Int = 12):Void {
        if (b == null) return;
        var w = Std.int(Math.max(4, b.width));
        var h = Std.int(Math.max(4, b.height));
        // Preserve the library's original frames, click callbacks and resize metadata.
        b.color = SURFACE;
        b.up_color = TEXT;
        b.over_color = ACCENT;
        b.down_color = ACCENT;
        b.up_toggle_color = ACCENT;
        b.over_toggle_color = ACCENT;
        b.down_toggle_color = ACCENT;
        positionLabel(b.label, b.labelOffsets, w, h, size, align);
        for (i in 0...b.labelAlphas.length) b.labelAlphas[i] = 1;
    }

    public static function skinMenu(menu:FlxUITabMenu, names:Array<String>):Void {
        // Keep the installed version's native tab layout and selection handling.
        var back = menu.getBack();
        if (back != null) {
            var w = Std.int(back.width);
            var h = Std.int(back.height);
            if (w > 0 && h > 0) {
                back.makeGraphic(w, h, PANEL, true);
                outline(back.pixels, 0, 0, w, h, BORDER);
                back.dirty = true;
            }
        }
        for (name in names) {
            var tab = menu.getTab(name);
            if (Std.isOfType(tab, FlxUIButton)) {
                var b:FlxUIButton = cast tab;
                b.up_color = TEXT;
                b.over_color = TEXT;
                b.down_color = TEXT;
                b.up_toggle_color = ACCENT;
                b.over_toggle_color = ACCENT;
                b.down_toggle_color = ACCENT;
                positionLabel(b.label, b.labelOffsets, Std.int(b.width), Std.int(b.height), 13, "center");
                b.color = SURFACE;
                for (i in 0...b.labelAlphas.length) b.labelAlphas[i] = 1;
            }
        }
    }

    public static function input(x:Float, y:Float, width:Int, value:String = "", size:Int = 14):FlxUIInputText {
        var field = new FlxUIInputText(x, y, width, value, size, TEXT, BG);
        skinInput(field);
        return field;
    }

    static function skinInput(field:FlxInputText):Void {
        field.font = font();
        field.color = TEXT;
        field.backgroundColor = BG;
        field.caretColor = ACCENT;
        field.fieldBorderColor = BORDER;
        field.fieldBorderThickness = 1;
    }

    public static function stepper(x:Float, y:Float, step:Float, value:Float, min:Float, max:Float, decimals:Int = 0):FlxUINumericStepper {
        // Explicit input field gives numeric values the same VCR styling as the form.
        var field = input(0, 0, 100, Std.string(value), 14);
        var result = new FlxUINumericStepper(x, y, step, value, min, max, decimals,
            FlxUINumericStepper.STACK_HORIZONTAL, field);
        for (member in result.members) {
            if (member == null) continue;
            if (Std.isOfType(member, FlxInputText)) skinInput(cast member);
            else if (Std.isOfType(member, FlxText)) {
                var label:FlxText = cast member;
                label.font = font();
                label.color = TEXT;
            } else member.color = 0xFF9BAFC3;
        }
        return result;
    }

    public static function check(x:Float, y:Float, label:String, width:Int = 200):FlxUICheckBox {
        var bg = new BitmapData(18, 18, true, BG);
        outline(bg, 0, 0, 18, 18, BORDER);
        var mark = new BitmapData(18, 18, true, 0);
        mark.fillRect(new Rectangle(2, 2, 14, 14), 0xFF1A716B);
        for (i in 0...4) mark.fillRect(new Rectangle(4 + i, 8 + i, 2, 2), TEXT);
        for (i in 0...7) mark.fillRect(new Rectangle(7 + i, 11 - i, 2, 2), TEXT);
        var c = new FlxUICheckBox(x, y, bg, mark, label, width);
        c.getLabel().setFormat(font(), 13, TEXT, "left");
        c.button.up_color = TEXT;
        c.button.over_color = ACCENT;
        c.button.down_color = ACCENT;
        return c;
    }

    public static function dropdown(x:Float, y:Float, width:Int, labels:Array<String>, callback:String->Void):FlxUIDropDownMenu {
        var background = box(0, 0, width, 28, BG);
        var header = new FlxUIDropDownHeader(width, background);
        var result = new FlxUIDropDownMenu(x, y, FlxUIDropDownMenu.makeStrIdLabelArray(labels, true), callback, header);
        skinDropdown(result);
        return result;
    }

    public static function skinDropdown(drop:FlxUIDropDownMenu):Void {
        drop.header.text.setFormat(font(), 13, TEXT, "left");
        drop.header.text.fieldWidth = Math.max(12, drop.header.background.width - 34);
        drop.header.text.wordWrap = false;
        drop.header.button.color = 0xFF8DA8C0;
        drop.dropPanel.color = PANEL;
        for (item in drop.list) skinUIBtn(item, "normal", "left", 12);
    }

    public static function laneColor(lane:Int):Int {
        return switch (lane % 4) {
            case 0: PURPLE;
            case 1: 0xFF6FB8FF;
            case 2: 0xFF81E3A0;
            default: 0xFFF28B9C;
        };
    }
}
