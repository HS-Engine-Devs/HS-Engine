package states.editors;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import openfl.display.BitmapData;
import openfl.geom.Rectangle;
import states.editors.charting.ChartSongSelectState;
import states.editors.charting.ChartEditorTheme as Theme;

private typedef EditorCard = {
    var background:FlxSprite;
    var outline:FlxSprite;
    var bar:FlxSprite;
    var title:FlxText;
    var action:FlxText;
    var accent:Int;
}

/** Shared editor workspace, with mouse and keyboard navigation. */
class EditorMenuState extends MusicBeatState
{
    static var curSelected:Int = 0;
    var cards:Array<EditorCard> = [];
    var status:FlxText;
    var leaving:Bool = false;
    var lastMouseX:Float = -1;
    var lastMouseY:Float = -1;

    override function create():Void
    {
        #if desktop
        DiscordClient.changePresence("In the Editor Menu", null);
        #end
        FlxG.mouse.visible = true;

        var margin = 32;
        var gap = 18;
        var width = FlxG.width;
        var height = FlxG.height;
        var top = 108;
        var cardW = Std.int((width - margin * 2 - gap) / 2);
        var cardH = Std.int((height - top - 88 - gap) / 2);

        add(Theme.box(0, 0, width, height, Theme.BG, 0));
        add(Theme.box(0, 0, width, 86, Theme.PANEL, 0));
        add(Theme.box(0, 85, width, 1, Theme.BORDER, 0));
        add(Theme.box(margin, 20, 4, 44, Theme.ACCENT, 0));
        add(Theme.text(margin + 16, 15, width - margin * 2 - 150, "EDITOR MENU", 32));
        add(Theme.text(margin + 17, 52, width - margin * 2 - 150, "Choose a workspace", 14, Theme.MUTED));
        add(Theme.button(width - margin - 120, 25, 120, 36, "ESC Back", requestExit));

        makeCard(0, margin, top, cardW, cardH, "Chart Editor",
            "Edit notes, holds, events and timing.\nPreview or playtest your chart.", Theme.ACCENT);
        makeCard(1, margin + cardW + gap, top, cardW, cardH, "Character Editor",
            "Configure character sprites, animations\nand offsets.", Theme.PURPLE);
        makeCard(2, margin, top + cardH + gap, cardW, cardH, "Stage Editor",
            "Build and position stage elements.\nAdjust camera and scene settings.", 0xFF79B6F4);
        makeCard(3, margin + cardW + gap, top + cardH + gap, cardW, cardH, "Week Editor",
            "Manage weeks, songs, difficulties\nand story menu portraits.", Theme.EVENT);

        add(Theme.box(margin, height - 71, width - margin * 2, 1, Theme.BORDER, 0));
        status = Theme.text(margin, height - 58, width - margin * 2, "", 14, Theme.ACCENT);
        add(status);
        add(Theme.text(margin, height - 28, width - margin * 2,
            "ARROWS  Navigate     ENTER  Open     ESC  Back", 13, Theme.MUTED, "right"));
        if (curSelected < 0 || curSelected >= cards.length) curSelected = 0;
        selectCard(curSelected, false);
        var mouse = FlxG.mouse.getScreenPosition();
        lastMouseX = mouse.x;
        lastMouseY = mouse.y;
        mouse.put();
        super.create();
    }

    function makeCard(index:Int, x:Int, y:Int, w:Int, h:Int, name:String, description:String, accent:Int):Void
    {
        var outline = Theme.box(x, y, w, h, Theme.BORDER, 0);
        add(outline);
        var background = Theme.box(x + 2, y + 2, w - 4, h - 4, Theme.PANEL, 0);
        add(background);
        var strip = Theme.box(x + 2, y + 2, 4, h - 4, accent, 0);
        add(strip);

        var iconSize = Std.int(Math.min(96, h - 60));
        var iconX = x + 24;
        var iconY = y + 25;
        add(Theme.box(iconX, iconY, iconSize, iconSize, Theme.BG, Theme.BORDER));
        var icon = new FlxSprite(iconX + (iconSize - 64) / 2, iconY + (iconSize - 64) / 2);
        icon.loadGraphic(makeIcon(index, accent));
        add(icon);

        var tx = iconX + iconSize + 22;
        var tw = x + w - tx - 18;
        var title = Theme.text(tx, y + 27, tw, name, 25);
        add(title);
        add(Theme.text(tx, y + 67, tw, description, 15, Theme.MUTED));

        var action = Theme.text(x + 24, y + h - 41, w - 48, "Open editor  >", 15, accent, "right");
        add(action);
        cards.push({background:background, outline:outline, bar:strip, title:title, action:action, accent:accent});
    }

    /** Tiny original pixel pictograms generated once, no external art dependency. */
    function makeIcon(index:Int, accent:Int):BitmapData
    {
        var b = new BitmapData(64, 64, true, 0);
        function rect(x:Int, y:Int, w:Int, h:Int, color:Int):Void {
            b.fillRect(new Rectangle(x, y, w, h), color);
        }
        switch (index) {
            case 0:
                for (i in 0...5) {
                    rect(8 + i * 12, 6, 1, 52, Theme.BORDER);
                    rect(8, 6 + i * 13, 49, 1, Theme.BORDER);
                }
                rect(11, 12, 7, 7, accent);
                rect(35, 25, 7, 7, accent);
                rect(23, 38, 7, 7, accent);
                rect(25, 45, 3, 10, accent);
                rect(47, 8, 7, 7, accent);
                rect(7, 32, 50, 2, Theme.TEXT);
            case 1:
                rect(20, 7, 24, 4, accent);
                rect(15, 11, 34, 24, accent);
                rect(20, 35, 24, 6, accent);
                rect(23, 19, 5, 6, Theme.BG);
                rect(36, 19, 5, 6, Theme.BG);
                rect(27, 30, 10, 3, Theme.BG);
                rect(13, 45, 38, 16, accent);
                rect(29, 42, 6, 19, Theme.TEXT);
            case 2:
                rect(5, 8, 54, 4, accent);
                rect(5, 12, 4, 44, accent);
                rect(55, 12, 4, 44, accent);
                rect(5, 56, 54, 3, accent);
                rect(13, 35, 12, 18, Theme.MUTED);
                rect(39, 27, 13, 26, Theme.MUTED);
                rect(27, 19, 9, 5, Theme.TEXT);
                rect(30, 24, 3, 15, Theme.TEXT);
                rect(21, 48, 23, 3, accent);
            case 3:
                rect(8, 12, 48, 3, accent);
                rect(8, 12, 3, 43, accent);
                rect(53, 12, 3, 43, accent);
                rect(8, 52, 48, 3, accent);
                rect(18, 5, 4, 13, Theme.TEXT);
                rect(42, 5, 4, 13, Theme.TEXT);
                rect(10, 23, 44, 2, accent);
                for (i in 0...3) {
                    rect(17, 30 + i * 7, 4, 4, accent);
                    rect(25, 30 + i * 7, 21, 3, Theme.MUTED);
                }
        }
        return b;
    }

    function selectCard(index:Int, sound:Bool = true):Void
    {
        if (index < 0 || index >= cards.length) return;
        var changed = index != curSelected;
        curSelected = index;
        for (i in 0...cards.length) {
            var c = cards[i];
            var selected = i == curSelected;
            c.outline.color = 0xFFFFFFFF;
            c.outline.pixels.fillRect(c.outline.pixels.rect, selected ? c.accent : Theme.BORDER);
            c.outline.dirty = true;
            c.background.pixels.fillRect(c.background.pixels.rect, selected ? 0xFF1B2B3B : Theme.PANEL);
            c.background.dirty = true;
            c.bar.alpha = selected ? 1 : 0.6;
            c.title.color = selected ? c.accent : Theme.TEXT;
            c.action.text = selected ? "Enter  /  Open editor  >" : "Open editor  >";
            c.action.alpha = selected ? 1 : 0.65;
        }
        status.color = Theme.ACCENT;
        status.text = index == 0 ? "Choose a song and difficulty" : "";
        if (changed && sound) FlxG.sound.play(Paths.sound("scrollMenu"));
    }

    override function update(elapsed:Float):Void
    {
        if (leaving || system.StateTransition.isBusy()) return;

        if (FlxG.keys.justPressed.ESCAPE || controls.BACK) { requestExit(); return; }
        if (controls.LEFT_P || controls.RIGHT_P) selectCard(curSelected ^ 1);
        if (controls.UP_P || controls.DOWN_P) selectCard((curSelected + 2) % 4);

        var mouse = FlxG.mouse.getScreenPosition();
        if (mouse.x != lastMouseX || mouse.y != lastMouseY || FlxG.mouse.justPressed) {
            for (i in 0...cards.length) {
                var card = cards[i].outline;
                if (mouse.x >= card.x && mouse.x < card.x + card.width
                    && mouse.y >= card.y && mouse.y < card.y + card.height) {
                    if (curSelected != i) selectCard(i);
                    if (FlxG.mouse.justPressed) openSelectedOption();
                    break;
                }
            }
        }
        lastMouseX = mouse.x;
        lastMouseY = mouse.y;
        mouse.put();
        if (!leaving && controls.ACCEPT) openSelectedOption();
        if (!leaving) super.update(elapsed);
    }

    function requestExit():Void
    {
        if (leaving) return;
        leaving = true;
        FlxG.mouse.visible = false;
        system.StateTransition.switchTo(new ModState());
    }

    function openSelectedOption():Void
    {
        if (leaving || system.StateTransition.isBusy()) return;
        var next:MusicBeatState = null;
        switch (curSelected) {
            case 0: next = new ChartSongSelectState();
            case 1: next = new states.editors.character.CharacterEditorState();
            case 2: next = new states.editors.stage.StageEditorState();
            case 3: next = new states.editors.week.WeekEditorState();
        }
        if (next != null) {
            Logger.info("Opening editor: " + Type.getClassName(Type.getClass(next)));
            leaving = true;
            FlxG.mouse.visible = false;
            system.StateTransition.switchTo(next);
        }
    }
}
