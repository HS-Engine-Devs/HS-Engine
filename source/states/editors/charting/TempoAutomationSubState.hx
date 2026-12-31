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
import system.BeatTempoCurve;
import system.Section.SwagSection;
import system.TimeSignature;
import system.TimeSignature.MeterData;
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
    // The point and interval selections are distinct. A point selects its
    // incoming interval (the first point selects its outgoing one).
    var segmentStart:TempoPoint;
    var tensionDragging:Int = 0; // 1: slider, 2: graph handle
    var handleGrabOffset:Float = 0;
    var lastHandleMouseY:Float = 0;
    var timeText:String = "";
    var bpmText:String = "";
    var beatsText:String = "";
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
    var beatsInput:FlxUIInputText;
    var durationLabel:FlxText;
    var durationPreviewKey:String;
    var curveButtons:Array<FlxButton> = [];
    var curveModes:Array<String> = ["linear","hold","curve","smooth"];
    var curveNames:Array<String> = ["Linear","Hold","Custom","Smooth"];
    var intervalLabel:FlxText;
    var tensionLabel:FlxText;
    var sliderTrack:FlxSprite;
    var sliderKnob:FlxSprite;
    var sliderX:Int;
    var sliderY:Int;
    var sliderW:Int;
    var modeButton:FlxButton;
    var domainButton:FlxButton;
    var lengthUnitButton:FlxButton;
    var sections:Array<SwagSection>;
    var useBars:Bool = false;
    var beatsPerBar:Float = 4;
    var lengthMeter:MeterData = {numerator:4,denominator:4};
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
        playhead:Float, onResult:Array<TempoPoint>->Void, ?sections:Array<SwagSection>) {
        super(0x00000000);
        this.points = TempoMap.clean(initial,baseBpm);
        this.enabled = enabled;
        this.baseBpm = baseBpm;
        this.duration = Math.max(1000,length);
        this.playhead = playhead;
        this.result = onResult;
        this.sections = sections;
        if (points.length == 0) points.push({time:0,bpm:baseBpm,curve:"linear"});
        if (!enabled && points.length == 1) points[0].curve = "linear";
        for (p in points) {
            duration = Math.max(duration,p.time);
            topBpm = Math.max(topBpm,Math.ceil(p.bpm/50)*50);
        }
        topBpm = Math.min(TempoMap.MAX_BPM,topBpm);
        selectPoint(points[0]);
    }

    override public function create():Void {
        super.create();
        suspendSoundHotkeys();
        var w = Std.int(Math.min(1060,FlxG.width-40));
        var h = Std.int(Math.min(632,FlxG.height-40));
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
        add(Theme.caption(x+20,y+44,w-40,"Click empty space to add | Click curve to select | Shift+click to insert | Right click to delete"));
        gx = x+76;
        gy = y+84;
        gw = w-100;
        gh = h-314;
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
        var row = y+h-148;
        add(Theme.caption(x+20,row-17,140,"TIME (SECONDS)"));
        add(Theme.caption(x+162,row-17,105,"BPM"));
        lengthUnitButton = Theme.button(x+272,row-22,136,20,"Length: Beats",toggleLengthUnit,"tab",11);
        add(lengthUnitButton);
        timeInput = Theme.input(x+20,row,128,"");
        bpmInput = Theme.input(x+162,row,98,"");
        beatsInput = Theme.input(x+272,row,136,"");
        add(timeInput);
        add(bpmInput);
        add(beatsInput);
        add(Theme.button(x+420,row-2,105,30,"Set point",setPoint));
        add(Theme.button(x+537,row-2,94,30,"Delete point",function() deletePoint(selected),"danger",12));
        durationLabel = Theme.caption(x+645,row-8,Math.max(1,w-665),"");
        add(durationLabel);

        var curveRow = y+h-89;
        intervalLabel = Theme.caption(x+20,curveRow-18,365,"");
        add(intervalLabel);
        for (i in 0...curveModes.length) {
            var mode = curveModes[i];
            var button = Theme.button(x+20+i*91,curveRow,83,29,curveNames[i],function() setCurve(mode));
            curveButtons.push(button);
            add(button);
        }

        add(Theme.caption(x+398,curveRow-18,145,"CURVE DOMAIN"));
        domainButton = Theme.button(x+398,curveRow,145,29,"",toggleCurveDomain);
        add(domainButton);
        sliderX = x+560;
        sliderY = curveRow+12;
        sliderW = w-592;
        tensionLabel = Theme.caption(sliderX,curveRow-18,sliderW,"");
        add(tensionLabel);
        sliderTrack = Theme.box(sliderX,sliderY,sliderW,6,Theme.BG,Theme.BORDER);
        add(sliderTrack);
        add(Theme.box(sliderX+Std.int((sliderW-1)/2),sliderY-4,1,14,Theme.MUTED,0));
        sliderKnob = Theme.box(sliderX,sliderY-6,9,18,Theme.ACCENT,0);
        add(sliderKnob);
        detail = Theme.caption(x+20,y+h-49,w-280,"");
        add(detail);
        add(Theme.button(x+w-244,y+h-50,106,36,"Cancel",function() finish(null)));
        add(Theme.button(x+w-128,y+h-50,108,36,"Apply",applyAutomation,"primary"));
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

    // Flixel processes sound shortcuts globally, independently of text focus.
    // Keep them suspended for the entire modal, including the first click
    // and fast keyboard input. Do not change the actual volume or mute state.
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
        // Also restore if the parent state is destroyed without Apply/Cancel.
        restoreSoundHotkeys();
        super.destroy();
    }

    function segmentEnd():TempoPoint {
        if (segmentStart == null) return null;
        var index = points.indexOf(segmentStart);
        return index >= 0 && index+1 < points.length ? points[index+1] : null;
    }

    function selectPoint(p:TempoPoint):Void {
        selected = p;
        var index = points.indexOf(p);
        segmentStart = index > 0 ? points[index-1] : (index == 0 && points.length > 1 ? p : null);
    }

    function selectSegment(p:TempoPoint):Void {
        segmentStart = p;
        selected = segmentEnd();
    }

    function setCurve(mode:String):Void {
        if (!commitPointFields() || segmentEnd() == null) return;
        // A newly chosen Custom curve gets a visible starting bend.
        if (mode == "curve" && segmentStart.curve != "curve" && TempoMap.tensionOf(segmentStart) == 0)
            segmentStart.tension = 0.5;
        segmentStart.curve = mode;
        enabled = true;
        updateFields();
        redraw();
    }

    function toggleLengthUnit():Void {
        if (!commitPointFields() || segmentEnd() == null) return;
        useBars = !useBars;
        updateFields();
        redraw();
    }

    /** Bar length at the LEFT point, measured using this edited tempo map.
        This is a fixed-meter conversion, not a walk across meter changes. */
    function meterForSegment():MeterData {
        if (sections == null || sections.length == 0 || segmentStart == null)
            return {numerator:4,denominator:4};
        var step = 0.0;
        var index = points.indexOf(segmentStart);
        for (i in 0...index)
            step += TempoMap.segmentBeats(points[i],points[i+1])*4;
        var boundary = 0.0;
        for (section in sections) {
            boundary += TimeSignature.sectionLength(section);
            if (step < boundary-0.0000001) return TimeSignature.of(section);
        }
        return TimeSignature.of(sections[sections.length-1]);
    }

    function toggleCurveDomain():Void {
        if (!commitPointFields() || segmentEnd() == null) return;
        segmentStart.domain = TempoMap.isBeatDomain(segmentStart) ? "time" : "beat";
        enabled = true;
        updateFields();
        redraw();
    }

    function setTension(value:Float):Void {
        if (segmentEnd() == null) return;
        value = Math.round(TempoMap.clampTension(value)*100)/100;
        if (segmentStart.curve == "curve" && TempoMap.tensionOf(segmentStart) == value) return;
        segmentStart.curve = "curve";
        segmentStart.tension = value;
        enabled = true;
        updateFields();
        redraw();
    }

    function handleVisible():Bool {
        var b = segmentEnd();
        if (b == null || segmentStart.curve == "hold" || b.bpm == segmentStart.bpm) return false;
        var mid = (b.time+segmentStart.time)*0.5;
        return mid >= viewStart && mid <= viewStart+span()
            && Math.abs(px(b.time)-px(segmentStart.time)) >= 30;
    }

    function handleX():Float {
        return px((segmentStart.time+segmentEnd().time)*0.5);
    }

    function handleY():Float {
        return py(TempoMap.segmentBpm(segmentStart,segmentEnd(),0.5));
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

    function exactTimeLabel(t:Float):String {
        var total = Std.int(Math.round(Math.max(0,t)));
        var seconds = Std.int(total/1000);
        return Std.int(seconds/60)+":"+StringTools.lpad(Std.string(seconds%60),"0",2)
            +"."+StringTools.lpad(Std.string(total%1000),"0",3);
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
        // Draw the same segment evaluator used by Conductor. Sample only the
        // visible interval, with enough samples for a smooth screen-space path.
        for (i in 0...points.length) {
            var a = points[i];
            var b = i+1 < points.length ? points[i+1] : null;
            var start = Math.max(a.time,viewStart);
            var end = Math.min(b == null ? duration : b.time,viewStart+span());
            if (end < start) continue;

            var highlighted = b != null && a == segmentStart;
            g.lineStyle(highlighted ? 4 : 2.5,highlighted ? 0xE6B873 : (enabled ? 0x59DEC9 : 0x98ACC2));
            if (b == null || a.curve == "hold") {
                g.moveTo(px(start),py(a.bpm));
                g.lineTo(px(end),py(a.bpm));
                if (b != null && b.time == end)
                    g.lineTo(px(end),py(b.bpm));
            } else {
                var length = b.time-a.time;
                var samples = Std.int(Math.max(1,Math.min(256,Math.ceil(Math.abs(px(end)-px(start))/4))));
                var sample = TempoMap.segmentSampler(a,b);
                for (j in 0...(samples+1)) {
                    var t = start+(end-start)*j/samples;
                    var bpm = sample((t-a.time)/length);
                    if (j == 0) g.moveTo(px(t),py(bpm)); else g.lineTo(px(t),py(bpm));
                }
            }
        }
        if (playhead >= viewStart && playhead <= viewStart+span()) {
            g.lineStyle(1,0xE6B873,0.85);
            g.moveTo(px(playhead),0);
            g.lineTo(px(playhead),gh-1);
        }
        if (handleVisible()) {
            var hx = handleX();
            var hy = handleY();
            g.lineStyle(2,0xE6B873);
            g.beginFill(0x131D2B);
            g.moveTo(hx,hy-7); g.lineTo(hx+7,hy);
            g.lineTo(hx,hy+7); g.lineTo(hx-7,hy); g.lineTo(hx,hy-7);
            g.endFill();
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
        var b = segmentEnd();
        var hasSegment = b != null;
        intervalLabel.text = hasSegment
            ? "INTERVAL " + exactTimeLabel(segmentStart.time) + " -> " + exactTimeLabel(b.time)
            : "INTERVAL (add a second point)";
        for (i in 0...curveButtons.length) {
            var activeMode = hasSegment && segmentStart.curve == curveModes[i];
            curveButtons[i].label.text = (activeMode ? "> " : "") + curveNames[i];
            curveButtons[i].active = hasSegment;
        }
        var beatDomain = hasSegment && TempoMap.isBeatDomain(segmentStart);
        domainButton.label.text = hasSegment ? (beatDomain ? "Beats" : "Seconds") : "--";
        domainButton.active = hasSegment;
        var tension = hasSegment ? TempoMap.tensionOf(segmentStart) : 0.0;
        var custom = hasSegment && segmentStart.curve == "curve";
        sliderKnob.x = sliderX+(sliderW-1)*(tension+1)*0.5-sliderKnob.width/2;
        sliderKnob.alpha = custom ? 1 : 0.45;
        var percent = Math.round(tension*100);
        tensionLabel.text = custom
            ? "TENSION " + (percent > 0 ? "+" : "") + percent + (beatDomain ? "%  (- early / + late)" : "%  (- late / + early)")
            : (hasSegment ? "TENSION (drag to use Custom)" : "TENSION (select interval first)");
        rangeLabel.text = Std.string(Math.round(zoom*100))+"%  /  "+points.length+" points";
        detail.text = !enabled ? "OFF: Apply restores section BPM."
            : (useBars ? "Bars use the meter at the interval start. Click the length unit to switch."
                : (beatDomain ? "BPM vs beats: logarithmic / exponential timing. Length moves the right point."
                    : "BPM vs seconds: legacy timing. Length moves the right point."));
        durationPreviewKey = null;
        refreshDurationLabel();
    }

    function updateFields():Void {
        if (selected == null) return;
        timeText = formatNumber(selected.time/1000,6);
        bpmText = Std.string(Math.round(selected.bpm*100)/100);
        timeInput.text = timeText;
        bpmInput.text = bpmText;
        var end = segmentEnd();
        if (useBars) {
            lengthMeter = meterForSegment();
            beatsPerBar = BeatTempoCurve.beatsInBars(1,lengthMeter.numerator,lengthMeter.denominator);
        } else beatsPerBar = 1;
        lengthUnitButton.label.text = useBars ? "Bars ("+TimeSignature.label(lengthMeter)+")" : "Length: Beats";
        lengthUnitButton.active = end != null;
        beatsText = end == null ? "" : formatNumber(TempoMap.segmentBeats(segmentStart,end)/beatsPerBar,6);
        beatsInput.text = beatsText;
        beatsInput.active = end != null;
        beatsInput.alpha = end != null ? 1 : 0.45;
        if (end == null) beatsInput.hasFocus = false;
    }

    function formatNumber(value:Float, decimals:Int):String {
        var factor = Math.pow(10,decimals);
        return Std.string(Math.fround(value*factor)/factor);
    }

    // Calculate with the proposed BPM, without mutating the endpoints on invalid input.
    function proposedBeatEnd(bpm:Float,beats:Float):Float {
        var end = segmentEnd();
        beats *= beatsPerBar;
        if (end == null || !Math.isFinite(beats) || beats <= 0
            || !Math.isFinite(bpm) || bpm < TempoMap.MIN_BPM || bpm > TempoMap.MAX_BPM)
            return Math.NaN;
        var a:TempoPoint = {time:segmentStart.time,bpm:selected == segmentStart ? bpm : segmentStart.bpm,
            curve:segmentStart.curve,tension:TempoMap.tensionOf(segmentStart),domain:segmentStart.domain};
        var b:TempoPoint = {time:end.time,bpm:selected == end ? bpm : end.bpm,
            curve:end.curve,tension:TempoMap.tensionOf(end)};
        return a.time + TempoMap.segmentDurationMs(a,b,beats);
    }

    function beatEndError(t:Float):String {
        if (!Math.isFinite(t) || segmentStart == null || t <= segmentStart.time)
            return "Enter a positive length.";
        if (t > duration + 0.000001 || Math.min(t,duration) <= segmentStart.time)
            return "Interval would end outside the track.";
        var end = segmentEnd();
        if (end == null) return "Select an interval first.";
        var next = points.indexOf(end)+1;
        if (next < points.length && t >= points[next].time)
            return "Interval would reach the next tempo point.";
        return null;
    }

    function refreshDurationLabel():Void {
        if (durationLabel == null) return;
        var key = timeInput.text+"|"+bpmInput.text+"|"+beatsInput.text;
        if (key == durationPreviewKey) return;
        durationPreviewKey = key;
        var end = segmentEnd();
        var label:String;
        if (end == null) {
            label = "Add a second point to set length.";
        } else if (beatsInput.text != beatsText) {
            var bpm = bpmInput.text != bpmText ? Std.parseFloat(bpmInput.text) : selected.bpm;
            var t = proposedBeatEnd(bpm,Std.parseFloat(beatsInput.text));
            var error = beatEndError(t);
            label = timeInput.text != timeText ? "Edit time OR length, not both."
                : (error != null ? error : "Preview: "+formatNumber((t-segmentStart.time)/1000,6)
                    +" s\nEnd: "+exactTimeLabel(t));
        } else {
            label = "Length: "+formatNumber((end.time-segmentStart.time)/1000,6)
                +" s\nEnd: "+exactTimeLabel(end.time);
        }
        if (durationLabel.text != label) durationLabel.text = label;
    }

    function sortPoints():Void points.sort(function(a,b) return a.time < b.time ? -1 : a.time > b.time ? 1 : 0);

    function hasPendingPoint():Bool {
        return selected != null && (timeInput.text != timeText || bpmInput.text != bpmText
            || beatsInput.text != beatsText);
    }

    function setPoint():Void {
        if (commitPointFields()) focusOff();
    }

    function commitPointFields():Bool {
        if (selected == null || !hasPendingPoint()) return true;
        // Preserve the exact old millisecond/float values when a field is unchanged.
        var t = timeInput.text != timeText ? Std.parseFloat(timeInput.text)*1000 : selected.time;
        var b = bpmInput.text != bpmText ? Std.parseFloat(bpmInput.text) : selected.bpm;
        var editBeats = beatsInput.text != beatsText;
        focusOff();
        if (editBeats && timeInput.text != timeText) {
            detail.text = "Edit either TIME or LENGTH, then Set point.";
            return false;
        }
        if (!Math.isFinite(t) || t < 0 || t > duration || !Math.isFinite(b) || b < TempoMap.MIN_BPM || b > TempoMap.MAX_BPM) {
            detail.text = "Invalid input: time must be inside the track, BPM 1-999.";
            return false;
        }
        if (editBeats) {
            var end = segmentEnd();
            var newTime = proposedBeatEnd(b,Std.parseFloat(beatsInput.text));
            var error = beatEndError(newTime);
            if (error != null) {
                detail.text = error;
                return false;
            }
            // No reorder, overwrite, or silent clipping of a musical interval.
            // A tiny tolerance is only for floating point error at the track end.
            selected.bpm = b;
            end.time = Math.min(duration,newTime);
            topBpm = Math.min(TempoMap.MAX_BPM,Math.max(topBpm,Math.ceil(b/50)*50));
            selectPoint(end);
            enabled = true;
            updateFields();
            redraw();
            return true;
        }
        var oldTime = selected.time;
        selected.time = selected == points[0] ? 0 : (timeInput.text == timeText ? selected.time : clip(t,0.001,duration));
        selected.bpm = b;
        topBpm = Math.min(TempoMap.MAX_BPM,Math.max(topBpm,Math.ceil(b/50)*50));
        for (p in points.copy()) if (p != selected && p.time == selected.time) points.remove(p);
        sortPoints();
        if (oldTime != selected.time || segmentEnd() == null) selectPoint(selected);
        enabled = true;
        updateFields();
        redraw();
        return true;
    }

    function applyAutomation():Void {
        if (enabled && !commitPointFields()) return;
        finish(enabled ? TempoMap.clean(points,baseBpm) : []);
    }

    function deletePoint(p:TempoPoint):Void {
        if (p == null || p == points[0]) return;
        var index = points.indexOf(p);
        if (index < 0) return;
        points.remove(p);
        selectPoint(points[Std.int(Math.min(index,points.length-1))]);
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

    function nearestSegment(x:Float,y:Float):TempoPoint {
        var time = viewStart+span()*x/(gw-1);
        for (i in 0...(points.length-1)) {
            var a = points[i];
            var b = points[i+1];
            if (a.curve == "hold" && Math.abs(px(b.time)-x) <= 7
                && y >= Math.min(py(a.bpm),py(b.bpm))-4
                && y <= Math.max(py(a.bpm),py(b.bpm))+4)
                return a;
            if (time < a.time || time > b.time) continue;
            var bpm = TempoMap.segmentBpm(a,b,(time-a.time)/(b.time-a.time));
            if (Math.abs(py(bpm)-y) <= 8) return a;
        }
        return null;
    }

    function focusOff():Void {
        timeInput.hasFocus = bpmInput.hasFocus = beatsInput.hasFocus = false;
    }

    override public function update(elapsed:Float):Void {
        if (finished) return;
        if (!FlxG.keys.pressed.ESCAPE) keysReady = true;
        if (keysReady && FlxG.keys.justPressed.ESCAPE) { finish(null); return; }
        if (FlxG.keys.justPressed.ENTER && (timeInput.hasFocus || bpmInput.hasFocus || beatsInput.hasFocus)) setPoint();
        var mouse = FlxG.mouse.getScreenPosition();
        var x = mouse.x-gx;
        var y = mouse.y-gy;
        mouse.put();
        var inside = x >= 0 && x < gw && y >= 0 && y < gh;
        if (inside && FlxG.mouse.wheel != 0) setZoom(zoom*Math.pow(1.5,FlxG.mouse.wheel),x/(gw-1));
        if (inside && FlxG.mouse.justPressedRight) {
            deletePoint(nearest(x,y));
        }
        var sliderHit = x+gx >= sliderX-6 && x+gx <= sliderX+sliderW+6
            && y+gy >= sliderY-10 && y+gy <= sliderY+16;
        if (FlxG.mouse.justPressed && (inside || sliderHit)) {
            if (commitPointFields()) {
                focusOff();
                if (sliderHit && segmentEnd() != null) {
                    tensionDragging = 1;
                } else if (inside) {
                    var hit = nearest(x,y);
                    var handleHit = handleVisible() && Math.abs(handleX()-x) <= 9 && Math.abs(handleY()-y) <= 9;
                    if (hit != null) {
                        selectPoint(hit);
                        dragging = true;
                        dragX = x;
                        dragY = y;
                        updateFields();
                        redraw();
                    } else if (handleHit && !FlxG.keys.pressed.SHIFT) {
                        tensionDragging = 2;
                        handleGrabOffset = y-handleY();
                        lastHandleMouseY = y;
                    } else {
                        var interval = FlxG.keys.pressed.SHIFT ? null : nearestSegment(x,y);
                        if (interval != null) {
                            selectSegment(interval);
                            updateFields();
                            redraw();
                        } else {
                            var t = clip(Math.round(viewStart+span()*x/(gw-1)),1,duration);
                            var newPoint:TempoPoint = {time:t,
                                bpm:Math.round(topBpm-(topBpm-TempoMap.MIN_BPM)*y/(gh-1)),curve:"linear",tension:0};
                            for (p in points.copy()) if (p.time == t) points.remove(p);
                            points.push(newPoint);
                            sortPoints();
                            selectPoint(newPoint);
                            enabled = true;
                            dragging = true;
                            dragX = x;
                            dragY = y;
                            updateFields();
                            redraw();
                        }
                    }
                }
            }
        }

        if (FlxG.mouse.pressed && tensionDragging != 0) {
            var end = segmentEnd();
            if (end != null) {
                if (tensionDragging == 1) {
                    setTension(2*(x+gx-sliderX)/(sliderW-1)-1);
                } else if (!FlxG.mouse.justPressed && y != lastHandleMouseY && end.bpm != segmentStart.bpm) {
                    lastHandleMouseY = y;
                    // The quartic custom family has midpoint range 1/16..15/16.
                    var bpm = topBpm-(topBpm-TempoMap.MIN_BPM)*(y-handleGrabOffset)/(gh-1);
                    var normalized = (bpm-segmentStart.bpm)/(end.bpm-segmentStart.bpm);
                    if (TempoMap.isBeatDomain(segmentStart)) {
                        // Find the exponential tension whose audio-time midpoint
                        // matches the dragged BPM. Positive tension is later.
                        var lo = -1.0;
                        var hi = 1.0;
                        for (i in 0...18) {
                            var mid = (lo+hi)*0.5;
                            var curve = new BeatTempoCurve(segmentStart.bpm,end.bpm,"curve",mid);
                            var value = (curve.bpmAtTimeFraction(0.5)-segmentStart.bpm)/(end.bpm-segmentStart.bpm);
                            if (value > normalized) lo = mid; else hi = mid;
                        }
                        setTension((lo+hi)*0.5);
                    } else {
                        setTension((normalized-0.5)/0.4375);
                    }
                }
            }
        } else if (!FlxG.mouse.pressed) tensionDragging = 0;

        if (dragging && FlxG.mouse.pressed && !FlxG.mouse.justPressed && (x != dragX || y != dragY)) {
            dragX = x; dragY = y;
            var t = selected == points[0] ? 0 : clip(Math.round(viewStart+span()*x/(gw-1)),1,duration);
            var b = clip(Math.round(topBpm-(topBpm-TempoMap.MIN_BPM)*y/(gh-1)),TempoMap.MIN_BPM,topBpm);
            if (selected.time != t || selected.bpm != b) {
                selected.time = t;
                selected.bpm = b;
                for (p in points.copy()) if (p != selected && p.time == t) points.remove(p);
                sortPoints();
                selectPoint(selected);
                enabled = true;
                updateFields();
                redraw();
            }
        } else if (!FlxG.mouse.pressed) dragging = false;
        super.update(elapsed);
        refreshDurationLabel();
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
