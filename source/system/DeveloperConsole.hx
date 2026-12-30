package system;

import Logger.LogEntry;
import system.ConsoleLogView.ConsoleRow;
import flixel.FlxG;
import haxe.Timer;
import lime.system.Clipboard;
import openfl.display.InteractiveObject;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.events.KeyboardEvent;
import openfl.events.MouseEvent;
import openfl.text.TextField;
import openfl.text.TextFormat;
import openfl.text.TextFormatAlign;
import openfl.ui.Mouse;

private typedef ConsoleButton = {
    var sprite:Sprite;
    var label:TextField;
    var action:Void->Void;
    var w:Float;
    var h:Float;
    var active:Bool;
}

/** Window-space log viewer, independent of gameplay cameras and FlxStates. */
class DeveloperConsole extends Sprite {
    static inline var TOGGLE_KEY:Int = 121; // F10
    static inline var BG:Int = 0x101722;
    static inline var PANEL:Int = 0x1B2736;
    static inline var BORDER:Int = 0x314557;
    static inline var ACCENT:Int = 0x67DDD2;
    static inline var MUTED:Int = 0x91A6B9;
    static inline var ROW_HEIGHT:Int = 19;
    static inline var UPDATE_INTERVAL:Float = 0.25;
    static var instance:DeveloperConsole;

    var titleText:TextField;
    var statusText:TextField;
    var helpText:TextField;
    var emptyText:TextField;
    var closeButton:ConsoleButton;
    var followButton:ConsoleButton;
    var copyButton:ConsoleButton;
    var clearButton:ConsoleButton;
    var filterButtons:Array<ConsoleButton> = [];
    var consoleLevels:Array<String> = ["ALL", "DEBUG", "INFO", "SUCCESS", "WARN", "ERROR", "FATAL", "PYTHON"];
    var rowFields:Array<TextField> = [];
    var scrollbar:Sprite;
    var logRows:Array<ConsoleRow> = [];
    var entries:Array<LogEntry> = [];
    var filtered:Array<LogEntry> = [];
    var formats:Map<Int,TextFormat> = new Map();
    var filter:String = "ALL";
    var follow:Bool = true;
    var toggleHeld:Bool = false;
    var clearedThrough:Int = 0;
    var lastSeen:Int = -1;
    var topRow:Int = 0;
    var columns:Int = 100;
    var visibleRows:Int = 1;
    var lastUpdate:Float = 0;
    var message:String = "";
    var messageUntil:Float = 0;
    var previousFocus:InteractiveObject;
    var logX:Float;
    var logY:Float;
    var logW:Float;
    var logH:Float;
    var panelH:Float;

    public static function install(parent:Sprite):Void {
        if (instance != null) return;
        instance = new DeveloperConsole();
        parent.addChild(instance);
        instance.attach();
    }

    function new() {
        super();
        visible = false;
        titleText = text(21,ACCENT,true);
        statusText = text(12,MUTED);
        helpText = text(12,MUTED);
        emptyText = text(14,MUTED);
        emptyText.text = "No matching log entries.";
        emptyText.defaultTextFormat = new TextFormat("_typewriter",14,MUTED,null,null,null,null,null,TextFormatAlign.CENTER);
        emptyText.text = "No matching log entries.";
        closeButton = button("CLOSE / F10",closeConsole);
        for (i in 0...consoleLevels.length) {
            var value = consoleLevels[i];
            filterButtons.push(button(value,function() changeFilter(value)));
        }
        followButton = button("FOLLOW: ON",toggleFollow);
        copyButton = button("COPY LOGS",copyLogs);
        clearButton = button("CLEAR VIEW",clearView);
        scrollbar = new Sprite();
        scrollbar.mouseEnabled = false;
        addChild(scrollbar);
        addEventListener(MouseEvent.MOUSE_WHEEL,mouseWheel);
        addEventListener(MouseEvent.MOUSE_DOWN,consumeMouse);
        addEventListener(MouseEvent.MOUSE_UP,consumeMouse);
        addEventListener(MouseEvent.CLICK,consumeMouse);
        addEventListener(MouseEvent.DOUBLE_CLICK,consumeMouse);
    }

    function attach():Void {
        // Capture events focused on a child, and also events targeted at Stage.
        stage.addEventListener(KeyboardEvent.KEY_DOWN,keyDown,true,10000);
        stage.addEventListener(KeyboardEvent.KEY_DOWN,keyDown,false,10000);
        stage.addEventListener(KeyboardEvent.KEY_UP,keyUp,true,10000);
        stage.addEventListener(KeyboardEvent.KEY_UP,keyUp,false,10000);
        stage.addEventListener(Event.DEACTIVATE,onDeactivate);
        stage.addEventListener(Event.RESIZE,onResize);
    }

    function onDeactivate(_:Event):Void { toggleHeld = false; }
    function onResize(_:Event):Void { if (visible) layout(); }

    function text(size:Int,color:Int,bold:Bool = false):TextField {
        var field = new TextField();
        field.defaultTextFormat = new TextFormat("_typewriter",size,color,bold);
        field.selectable = false;
        field.mouseEnabled = false;
        field.multiline = false;
        field.wordWrap = false;
        addChild(field);
        return field;
    }

    function button(label:String,action:Void->Void):ConsoleButton {
        var sprite = new Sprite();
        sprite.buttonMode = true;
        sprite.mouseChildren = false;
        var caption = new TextField();
        caption.mouseEnabled = false;
        caption.selectable = false;
        caption.defaultTextFormat = new TextFormat("_typewriter",12,ConsoleLogView.TEXT,true,null,null,null,null,TextFormatAlign.CENTER);
        caption.text = label;
        sprite.addChild(caption);
        var b:ConsoleButton = {sprite:sprite,label:caption,action:action,w:80,h:27,active:false};
        sprite.addEventListener(MouseEvent.CLICK,function(e:MouseEvent) {
            e.stopImmediatePropagation();
            b.action();
        });
        sprite.addEventListener(MouseEvent.MOUSE_OVER,function(_:MouseEvent) paintButton(b,true));
        sprite.addEventListener(MouseEvent.MOUSE_OUT,function(_:MouseEvent) paintButton(b,false));
        addChild(sprite);
        return b;
    }

    function placeButton(b:ConsoleButton,x:Float,y:Float,w:Float,h:Float):Void {
        b.sprite.x = x; b.sprite.y = y; b.w = w; b.h = h;
        b.label.width = w; b.label.height = h; b.label.y = 5;
        paintButton(b,false);
    }

    function paintButton(b:ConsoleButton,hover:Bool):Void {
        var g = b.sprite.graphics;
        g.clear();
        g.lineStyle(1,b.active ? ACCENT : BORDER);
        g.beginFill(b.active ? 0x214B50 : hover ? 0x344656 : PANEL);
        g.drawRect(0,0,b.w,b.h);
        g.endFill();
        b.label.textColor = b.label.text == "PYTHON" ? ConsoleLogView.PYTHON_CATEGORY : (b.active ? ACCENT : ConsoleLogView.TEXT);
    }

    function position(field:TextField,x:Float,y:Float,w:Float,h:Float):Void {
        field.x = x; field.y = y; field.width = Math.max(1,w); field.height = h;
    }

    function layout():Void {
        var w = stage.stageWidth;
        var h = stage.stageHeight;
        var margin = w < 640 ? 10 : 20;
        panelH = Math.min(h,Math.max(300,Math.round(h * 0.79)));
        var inner = Math.max(1,w-margin*2);
        var g = graphics;
        g.clear();
        // Backdrop intercepts mouse input without stopping the game/audio.
        g.beginFill(0x000000,0.42); g.drawRect(0,0,w,h); g.endFill();
        g.beginFill(BG); g.drawRect(0,0,w,panelH); g.endFill();
        g.beginFill(ACCENT); g.drawRect(0,panelH-2,w,2); g.endFill();
        g.beginFill(ACCENT); g.drawRect(margin,17,3,28); g.endFill();
        position(titleText,margin+10,15,Math.max(1,inner-142),32);
        titleText.text = w < 480 ? "CONSOLE" : "ENGINE CONSOLE";
        placeButton(closeButton,w-margin-124,17,124,27);
        var gap = 5;
        var filterColumns = w < 700 ? 4 : 8;
        var filterWidth = Math.floor((inner-gap*(filterColumns-1))/filterColumns);
        for (i in 0...filterButtons.length) {
            placeButton(filterButtons[i],margin+(i%filterColumns)*(filterWidth+gap),
                57+Math.floor(i/filterColumns)*32,filterWidth,27);
        }
        var actionY = 57+Math.ceil(consoleLevels.length/filterColumns)*32+4;
        var actionWidth = Math.min(140,Math.floor((inner-2*gap)/3));
        placeButton(followButton,margin,actionY,actionWidth,27);
        placeButton(copyButton,margin+actionWidth+gap,actionY,actionWidth,27);
        placeButton(clearButton,margin+2*(actionWidth+gap),actionY,actionWidth,27);
        position(statusText,margin,actionY+31,inner,21);
        logX = margin+8; logY = actionY+57;
        logW = Math.max(1,inner-24); logH = Math.max(1,panelH-logY-35);
        g.lineStyle(1,BORDER); g.beginFill(0x0B111A); g.drawRect(margin,logY-3,inner,logH+6); g.endFill();
        visibleRows = Std.int(Math.max(0,Math.floor(logH/ROW_HEIGHT)));
        // Measure the actual system mono font instead of assuming its width.
        if (rowFields.length == 0) rowFields.push(text(13,ConsoleLogView.TEXT));
        var measure = rowFields[0];
        measure.text = "MMMMMMMMMM";
        var charWidth = Math.max(1,measure.textWidth/10);
        columns = Std.int(Math.max(12,Math.floor((logW-6)/charWidth)));
        while (rowFields.length < visibleRows) rowFields.push(text(13,ConsoleLogView.TEXT));
        for (i in 0...rowFields.length) {
            position(rowFields[i],logX,logY+i*ROW_HEIGHT,logW,ROW_HEIGHT+2);
            rowFields[i].visible = false;
        }
        position(emptyText,logX,logY+Math.max(0,logH/2-12),logW,25);
        position(helpText,margin,panelH-27,inner,23);
        helpText.text = w < 640 ? "LIVE | ESC close | Wheel scroll" : "LIVE - game continues   |   F10 / ESC close   |   Wheel / PgUp / PgDn scroll   |   Ctrl+C copy";
        refresh(true);
    }

    function openConsole():Void {
        if (visible) return;
        visible = true;
        previousFocus = stage.focus;
        stage.focus = this;
        // Drop keys/mouse held before opening so closing cannot leave stuck controls.
        FlxG.keys.reset();
        FlxG.mouse.reset();
        Mouse.show();
        follow = true;
        layout();
        lastUpdate = Timer.stamp();
        addEventListener(Event.ENTER_FRAME,tick);
    }

    function closeConsole():Void {
        if (!visible) return;
        visible = false;
        removeEventListener(Event.ENTER_FRAME,tick);
        FlxG.keys.reset();
        FlxG.mouse.reset();
        stage.focus = previousFocus != null && previousFocus.stage == stage ? previousFocus : null;
        previousFocus = null;
        if (!FlxG.mouse.visible || !FlxG.mouse.useSystemCursor) Mouse.hide();
    }

    function keyDown(e:KeyboardEvent):Void {
        if (e.keyCode == TOGGLE_KEY) {
            e.stopImmediatePropagation();
            if (!toggleHeld) {
                toggleHeld = true;
                if (visible) closeConsole(); else openConsole();
            }
            return;
        }
        if (!visible) return;
        e.stopImmediatePropagation();
        switch (e.keyCode) {
            case 27: closeConsole(); // Escape
            case 33: scroll(-Std.int(Math.max(1,visibleRows-1))); // PgUp
            case 34: scroll(Std.int(Math.max(1,visibleRows-1))); // PgDn
            case 38: scroll(-1);
            case 40: scroll(1);
            case 36: follow=false; topRow=0; render(); // Home
            case 35: follow=true; render(); // End
            case 67: if (e.ctrlKey) copyLogs();
            default:
        }
    }

    function keyUp(e:KeyboardEvent):Void {
        if (e.keyCode == TOGGLE_KEY) { toggleHeld=false; e.stopImmediatePropagation(); }
        else if (visible) e.stopImmediatePropagation();
    }

    function consumeMouse(e:MouseEvent):Void { if (visible) e.stopPropagation(); }
    function mouseWheel(e:MouseEvent):Void {
        e.stopImmediatePropagation();
        if (visible) scroll(-e.delta*3);
    }

    function tick(_:Event):Void {
        var now = Timer.stamp();
        if (now-lastUpdate < UPDATE_INTERVAL) return;
        lastUpdate = now;
        Mouse.show();
        if (Logger.latestEntryId() != lastSeen) refresh(false);
        else if (message != "" && now >= messageUntil) { message = ""; updateStatus(); }
    }

    function refresh(force:Bool):Void {
        // Skip expensive wrapping if hidden; opening always forces a snapshot.
        if (!visible) return;
        var newest = Logger.latestEntryId();
        if (!force && newest == lastSeen) return;
        var anchor:ConsoleRow = !follow && topRow >= 0 && topRow < logRows.length ? logRows[topRow] : null;
        entries = Logger.recentEntries();
        lastSeen = entries.length == 0 ? 0 : entries[entries.length-1].id;
        filtered = ConsoleLogView.filtered(entries,filter,clearedThrough);
        logRows = ConsoleLogView.rows(filtered,columns);
        if (anchor != null) {
            topRow = Std.int(Math.max(0,logRows.length-visibleRows));
            for (i in 0...logRows.length) {
                var row = logRows[i];
                if (row.id > anchor.id || (row.id == anchor.id && row.part >= anchor.part)) { topRow=i; break; }
            }
        }
        render();
    }

    function changeFilter(value:String):Void {
        filter=value;
        follow=true;
        message="";
        refresh(true);
    }

    function toggleFollow():Void { follow=!follow; render(); }
    function scroll(delta:Int):Void {
        follow=false;
        topRow += delta;
        render();
    }

    function notify(text:String):Void {
        message=text;
        messageUntil=Timer.stamp()+3;
        updateStatus();
    }

    function clearView():Void {
        clearedThrough = Logger.latestEntryId();
        follow=true;
        refresh(true);
        notify("View cleared (log files kept)");
    }

    function copyLogs():Void {
        try {
            // Copy complete filtered records, including rows outside the viewport.
            var all = ConsoleLogView.filtered(Logger.recentEntries(),filter,clearedThrough);
            if (all.length == 0) { notify("No entries to copy"); return; }
            Clipboard.text = [for (entry in all) entry.plain].join("\n");
            notify("Copied " + all.length + " entries");
        } catch (_:Dynamic) { notify("Clipboard unavailable"); }
    }

    function format(color:Int):TextFormat {
        var f = formats.get(color);
        if (f == null) {
            f = new TextFormat("_typewriter",13,color);
            formats.set(color,f);
        }
        return f;
    }

    function render():Void {
        var maxTop = Std.int(Math.max(0,logRows.length-visibleRows));
        topRow = follow ? maxTop : Std.int(Math.max(0,Math.min(maxTop,topRow)));
        for (i in 0...rowFields.length) {
            var field = rowFields[i];
            var index = topRow+i;
            field.visible = i < visibleRows && index < logRows.length;
            if (!field.visible) continue;
            var row = logRows[index];
            field.text = [for (span in row.spans) span.text].join("");
            var offset = 0;
            for (span in row.spans) {
                var end = offset+span.text.length;
                // TextField and native string indexing can differ for Unicode.
                var safeEnd = Std.int(Math.min(field.length,end));
                if (safeEnd > offset) field.setTextFormat(format(span.color),offset,safeEnd);
                offset=end;
            }
        }
        emptyText.visible = logRows.length == 0 && visibleRows > 1;
        var sg = scrollbar.graphics;
        sg.clear();
        if (visibleRows > 0 && maxTop > 0) {
            var thumbH = Math.max(12,logH*visibleRows/logRows.length);
            sg.beginFill(BORDER); sg.drawRect(logX+logW+4,logY,4,logH); sg.endFill();
            sg.beginFill(ACCENT); sg.drawRect(logX+logW+4,logY+(logH-thumbH)*topRow/maxTop,4,thumbH); sg.endFill();
        }
        for (i in 0...filterButtons.length) {
            filterButtons[i].active=consoleLevels[i]==filter;
            paintButton(filterButtons[i],false);
        }
        followButton.active=follow;
        followButton.label.text=follow ? "FOLLOW: ON" : "FOLLOW: OFF";
        paintButton(followButton,false);
        updateStatus();
    }

    function updateStatus():Void {
        if (message != "" && Timer.stamp() >= messageUntil) message="";
        statusText.text = message != "" ? message : filtered.length + " entries  /  " + entries.length + " buffered  |  "
            + (logRows.length == 0 ? "0 rows" : (topRow+1)+"-"+Std.int(Math.min(topRow+visibleRows,logRows.length))+" / "+logRows.length+" rows");
    }
}
