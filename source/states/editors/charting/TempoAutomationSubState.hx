package states.editors.charting;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxSubState;
import flixel.input.keyboard.FlxKey;
import flixel.addons.ui.FlxUIInputText;
import flixel.text.FlxText;
import flixel.ui.FlxButton;
import openfl.display.Shape;
import openfl.geom.Rectangle;
import system.TempoMap;
import system.TempoMap.TempoPoint;
import states.editors.charting.ChartEditorTheme as Theme;

/** Editing is transactional. Only Apply writes to the song; Cancel never does. */
class TempoAutomationSubState extends FlxSubState {
    var points:Array<TempoPoint>;
    var baseBpm:Float;
    var duration:Float;
    var playhead:Float;
    var result:Array<TempoPoint>->Void;
    var selected:TempoPoint;
    var enabled:Bool;
    var dragging:Bool = false;
    var dragX:Float;
    var dragY:Float;
    var finished:Bool = false;
    var keysReady:Bool = false;
    var soundHotkeysSuspended:Bool = false;
    var previousMuteKeys:Array<FlxKey>;
    var previousVolumeDownKeys:Array<FlxKey>;
    var previousVolumeUpKeys:Array<FlxKey>;
    var graph:FlxSprite;
    var timeInput:FlxUIInputText;
    var bpmInput:FlxUIInputText;
    var curveButton:FlxButton;
    var modeButton:FlxButton;
    var detail:FlxText;
    var rangeLabel:FlxText;
    var yLabels:Array<FlxText> = [];
    var xLabels:Array<FlxText> = [];
    var gx:Int;
    var gy:Int;
    var gw:Int;
    var gh:Int;
    var viewStart:Float = 0;
    var zoom:Float = 1;
    var topBpm:Float = 300;

    public function new(initial:Array<TempoPoint>, enabled:Bool, baseBpm:Float, length:Float,
        playhead:Float, onResult:Array<TempoPoint>->Void) {
        super(0x00000000);
        this.points = TempoMap.clean(initial,baseBpm);
        this.enabled = enabled;
        this.baseBpm = baseBpm;
        this.duration = Math.max(1000,length);
        this.playhead = playhead;
        this.result = onResult;
        if (points.length == 0) points.push({time:0,bpm:baseBpm,curve:"linear"});
        if (!enabled && points.length == 1) points[0].curve = "linear";
        for (p in points) {
            duration = Math.max(duration,p.time);
            topBpm = Math.max(topBpm,Math.ceil(p.bpm/50)*50);
        }
        topBpm = Math.min(TempoMap.MAX_BPM,topBpm);
        selected = points[0];
    }

    override public function create():Void {
        super.create();
        suspendSoundHotkeys();
        var w = Std.int(Math.min(1060,FlxG.width-40));
        var h = Std.int(Math.min(590,FlxG.height-40));
        var x = Std.int((FlxG.width-w)/2);
        var y = Std.int((FlxG.height-h)/2);
        add(Theme.box(0,0,FlxG.width,FlxG.height,0xCC0B111B,0));
        add(Theme.box(x,y,w,h));
        add(Theme.heading(x+20,y+14,w-40,"Tempo automation"));
        modeButton = Theme.button(x+w-248,y+10,228,32,"",function() {
            enabled = !enabled;
            redraw();
        });
        add(modeButton);
        add(Theme.caption(x+20,y+44,w-40,"Click to add | Drag to move | Right click to delete | Wheel to zoom"));
        gx = x+76;
        gy = y+84;
        gw = w-100;
        gh = h-285;
        add(Theme.caption(x+12,gy-20,57,"BPM"));
        graph = Theme.box(gx,gy,gw,gh,Theme.BG);
        add(graph);
        for (i in 0...6) {
            var label = Theme.text(x+12,gy+i*(gh-1)/5-8,57,"",12,Theme.MUTED,"right");
            yLabels.push(label);
            add(label);
        }
        for (i in 0...5) {
            var label = Theme.text(gx+i*(gw-1)/4-45,gy+gh+5,90,"",12,Theme.MUTED,"center");
            xLabels.push(label);
            add(label);
        }
        var yControls = gy+gh+32;
        add(Theme.button(gx,yControls,60,28,"<<",function() pan(-0.75)));
        add(Theme.button(gx+68,yControls,60,28,"<",function() pan(-0.25)));
        add(Theme.button(gx+136,yControls,60,28,"-",function() setZoom(zoom/2,0.5)));
        add(Theme.button(gx+204,yControls,60,28,"+",function() setZoom(zoom*2,0.5)));
        add(Theme.button(gx+272,yControls,60,28,">",function() pan(0.25)));
        add(Theme.button(gx+340,yControls,60,28,">>",function() pan(0.75)));
        rangeLabel = Theme.caption(gx+410,yControls+5,gw-410,"");
        add(rangeLabel);
        var row = y+h-115;
        add(Theme.caption(x+20,row-17,140,"TIME (SECONDS)"));
        add(Theme.caption(x+162,row-17,105,"BPM"));
        timeInput = Theme.input(x+20,row,128,"");
        bpmInput = Theme.input(x+162,row,98,"");
        add(timeInput);
        add(bpmInput);
        add(Theme.button(x+272,row-2,110,30,"Set point",setPoint));
        curveButton = Theme.button(x+394,row-2,160,30,"",function() {
            if (selected == null) return;
            selected.curve = selected.curve == "hold" ? "linear" : "hold";
            enabled = true;
            redraw();
        });
        add(curveButton);
        add(Theme.button(x+566,row-2,94,30,"Delete",function() deletePoint(selected),"danger"));
        detail = Theme.caption(x+20,y+h-74,w-280,"");
        add(detail);
        add(Theme.button(x+w-244,y+h-52,106,36,"Cancel",function() finish(null)));
        add(Theme.button(x+w-128,y+h-52,108,36,"Apply",function() finish(enabled ? TempoMap.clean(points,baseBpm) : []),"primary"));
        // Chart camera follows the scrolled note grid. Modal UI is screen-space.
        for (member in members) {
            if (Std.isOfType(member,FlxSprite)) {
                var sprite:FlxSprite = cast member;
                sprite.scrollFactor.set();
            }
        }
        updateFields();
        redraw();
    }

    function suspendSoundHotkeys():Void {
        if (soundHotkeysSuspended) return;
        previousMuteKeys = FlxG.sound.muteKeys;
        previousVolumeDownKeys = FlxG.sound.volumeDownKeys;
        previousVolumeUpKeys = FlxG.sound.volumeUpKeys;
        FlxG.sound.muteKeys = [];
        FlxG.sound.volumeDownKeys = [];
        FlxG.sound.volumeUpKeys = [];
        soundHotkeysSuspended = true;
    }

    function restoreSoundHotkeys():Void {
        if (!soundHotkeysSuspended) return;
        FlxG.sound.muteKeys = previousMuteKeys;
        FlxG.sound.volumeDownKeys = previousVolumeDownKeys;
        FlxG.sound.volumeUpKeys = previousVolumeUpKeys;
        soundHotkeysSuspended = false;
    }

    override public function destroy():Void {
        restoreSoundHotkeys();
        super.destroy();
    }

    inline function span():Float return duration/zoom;
    inline function px(t:Float):Float return (t-viewStart)/span()*(gw-1);
    inline function py(b:Float):Float return (1-(b-TempoMap.MIN_BPM)/(topBpm-TempoMap.MIN_BPM))*(gh-1);
    inline function clip(v:Float,min:Float,max:Float):Float return Math.max(min,Math.min(max,v));

    function timeLabel(t:Float):String {
        var seconds = Std.int(Math.max(0,t)/1000);
        var result = Std.int(seconds/60)+":"+StringTools.lpad(Std.string(seconds%60),"0",2);
        if (span() < 30000) result += "."+StringTools.lpad(Std.string(Std.int(Math.max(0,t)%1000/10)),"0",2);
        return result;
    }

    function redraw():Void {
        if (graph == null) return;
        var bitmap = graph.pixels;
        bitmap.fillRect(new Rectangle(0,0,gw,gh),Theme.BG);
        var drawing = new Shape();
        var g = drawing.graphics;
        for (i in 0...21) {
            var x = i*(gw-1)/20;
            g.lineStyle(1,i%5 == 0 ? 0x30445B : 0x192838);
            g.moveTo(x,0); g.lineTo(x,gh-1);
        }
        for (i in 0...6) {
            var y = i*(gh-1)/5;
            g.lineStyle(1,0x30445B);
            g.moveTo(0,y); g.lineTo(gw-1,y);
            yLabels[i].text = Std.string(Math.round(topBpm-(topBpm-TempoMap.MIN_BPM)*i/5));
        }
        for (i in 0...5) xLabels[i].text = timeLabel(viewStart+span()*i/4);
        var map = TempoMap.create(points,baseBpm);
        if (map != null) {
            // Draw the exact piecewise tempo function with true vertical jumps.
            for (i in 0...map.points.length) {
                var a = map.points[i];
                var b = i+1 < map.points.length ? map.points[i+1] : null;
                var start = Math.max(a.time,viewStart);
                var end = Math.min(b == null ? duration : b.time,viewStart+span());
                if (end < start) continue;
                var endBpm = a.curve == "hold" || b == null ? a.bpm
                    : a.bpm+(b.bpm-a.bpm)*(end-a.time)/(b.time-a.time);
                var startBpm = a.curve == "hold" || b == null ? a.bpm
                    : a.bpm+(b.bpm-a.bpm)*(start-a.time)/(b.time-a.time);
                g.lineStyle(3,enabled ? 0x59DEC9 : 0x98ACC2);
                g.moveTo(px(start),py(startBpm));
                g.lineTo(px(end),py(endBpm));
                if (b != null && a.curve == "hold" && b.time == end) g.lineTo(px(end),py(b.bpm));
            }
        }
        if (playhead >= viewStart && playhead <= viewStart+span()) {
            g.lineStyle(1,0xE6B873,0.85);
            g.moveTo(px(playhead),0);
            g.lineTo(px(playhead),gh-1);
        }
        for (p in points) if (p.time >= viewStart && p.time <= viewStart+span()) {
            g.lineStyle(2,p == selected ? 0xFFFFFF : 0x59DEC9);
            g.beginFill(p == selected ? 0x59DEC9 : 0x131D2B);
            g.drawCircle(px(p.time),py(p.bpm),p == selected ? 6 : 4);
            g.endFill();
        }
        bitmap.draw(drawing);
        graph.dirty = true;
        modeButton.label.text = enabled ? "Automation: ON" : "Automation: OFF";
        curveButton.label.text = selected == null ? "No point" : selected.curve == "hold" ? "Curve: Hold" : "Curve: Linear";
        rangeLabel.text = Std.string(Math.round(zoom*100))+"%  /  "+points.length+" points";
        detail.text = !enabled ? "OFF: Apply restores normal section BPM." : "ON: curve overrides section BPM and BPM change events. Audio stays unchanged.";
    }

    function updateFields():Void {
        if (selected == null) return;
        timeInput.text = Std.string(Math.round(selected.time)/1000);
        bpmInput.text = Std.string(Math.round(selected.bpm*100)/100);
    }

    function sortPoints():Void points.sort(function(a,b) return a.time < b.time ? -1 : a.time > b.time ? 1 : 0);

    function setPoint():Void {
        if (selected == null) return;
        var t = Std.parseFloat(timeInput.text)*1000;
        var b = Std.parseFloat(bpmInput.text);
        timeInput.hasFocus = bpmInput.hasFocus = false;
        if (!Math.isFinite(t) || t < 0 || t > duration || !Math.isFinite(b) || b < TempoMap.MIN_BPM || b > TempoMap.MAX_BPM) {
            detail.text = "Invalid input: time must be inside the track, BPM 1-999.";
            return;
        }
        selected.time = selected == points[0] ? 0 : clip(t,1,duration);
        selected.bpm = b;
        topBpm = Math.min(TempoMap.MAX_BPM,Math.max(topBpm,Math.ceil(b/50)*50));
        for (p in points.copy()) if (p != selected && p.time == selected.time) points.remove(p);
        sortPoints();
        enabled = true;
        updateFields();
        redraw();
    }

    function deletePoint(p:TempoPoint):Void {
        if (p == null || p == points[0]) return;
        points.remove(p);
        selected = points[0];
        enabled = true;
        updateFields();
        redraw();
    }

    function pan(part:Float):Void {
        viewStart = clip(viewStart+span()*part,0,duration-span());
        redraw();
    }

    function setZoom(value:Float, anchor:Float):Void {
        var t = viewStart+span()*anchor;
        zoom = clip(value,1,Math.max(1,duration/1000));
        viewStart = clip(t-span()*anchor,0,duration-span());
        redraw();
    }

    function nearest(x:Float,y:Float):TempoPoint {
        var hit:TempoPoint = null;
        var best:Float = 100;
        for (p in points) {
            var dx = px(p.time)-x;
            var dy = py(p.bpm)-y;
            var d = dx*dx+dy*dy;
            if (d <= best) { best = d; hit = p; }
        }
        return hit;
    }

    override public function update(elapsed:Float):Void {
        if (finished) return;
        if (!FlxG.keys.pressed.ESCAPE) keysReady = true;
        if (keysReady && FlxG.keys.justPressed.ESCAPE) { finish(null); return; }
        if (FlxG.keys.justPressed.ENTER && (timeInput.hasFocus || bpmInput.hasFocus)) setPoint();
        var mouse = FlxG.mouse.getScreenPosition();
        var x = mouse.x-gx;
        var y = mouse.y-gy;
        mouse.put();
        var inside = x >= 0 && x < gw && y >= 0 && y < gh;
        if (inside && FlxG.mouse.wheel != 0) setZoom(zoom*Math.pow(1.5,FlxG.mouse.wheel),x/(gw-1));
        if (inside && FlxG.mouse.justPressedRight) deletePoint(nearest(x,y));
        if (inside && FlxG.mouse.justPressed) {
            timeInput.hasFocus = bpmInput.hasFocus = false;
            var hit = nearest(x,y);
            if (hit != null) selected = hit;
            else {
                var t = clip(Math.round(viewStart+span()*x/(gw-1)),1,duration);
                selected = {time:t,bpm:Math.round(topBpm-(topBpm-TempoMap.MIN_BPM)*y/(gh-1)),curve:"linear"};
                for (p in points.copy()) if (p.time == t) points.remove(p);
                points.push(selected);
                sortPoints();
                enabled = true;
            }
            dragging = true;
            dragX = x;
            dragY = y;
            updateFields();
            redraw();
        }
        if (dragging && FlxG.mouse.pressed && !FlxG.mouse.justPressed && (x != dragX || y != dragY)) {
            dragX = x; dragY = y;
            var t = selected == points[0] ? 0 : clip(Math.round(viewStart+span()*x/(gw-1)),1,duration);
            var b = clip(Math.round(topBpm-(topBpm-TempoMap.MIN_BPM)*y/(gh-1)),TempoMap.MIN_BPM,topBpm);
            if (selected.time != t || selected.bpm != b) {
                selected.time = t;
                selected.bpm = b;
                for (p in points.copy()) if (p != selected && p.time == t) points.remove(p);
                sortPoints();
                enabled = true;
                updateFields();
                redraw();
            }
        } else if (!FlxG.mouse.pressed) dragging = false;
        super.update(elapsed);
    }

    function finish(value:Array<TempoPoint>):Void {
        if (finished) return;
        finished = true;
        var cb = result;
        result = null;
        if (cb != null) cb(value);
        restoreSoundHotkeys();
        close();
    }
}
