package states.editors.charting;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxSubState;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.math.FlxMath;
import flixel.system.FlxSound;
import flixel.text.FlxText;
import system.PlayerSettings;
import system.Conductor;
import game.Note;
import game.NoteSkin;
import game.Event.ChartEvent;
import game.SustainMath;
import game.NoteSplash;
import game.StrumVisuals;
import system.Song.SwagSong;

private typedef PreviewSegment = {
    var time:Float;
    var hit:Bool;
    var missed:Bool;
}

private typedef PreviewNote = {
    var time:Float;
    var endTime:Float;
    var lane:Int;
    var type:String;
    var headKey:String;
    var bodyKey:String;
    var capKey:String;
    var head:FlxSprite;
    var body:FlxSprite;
    var cap:FlxSprite;
    var capHeight:Float;
    var holdStarted:Bool;
    var segments:Array<PreviewSegment>;
    var firstSegment:Int;
    var nextSegment:Int;
    var ignored:Bool;
    var judged:Bool;
    var hit:Bool;
    var holdBroken:Bool;
    var carry:Bool;
}

/** Arrow-only practice, including visual noteskin events. No stage or characters. */
class ChartPreviewSubState extends FlxSubState {
    var song:SwagSong;
    var vocals:FlxSound;
    var music:FlxSound;
    var startTime:Float;
    var position:Float;
    var onExit:Float->Void;
    var previousComplete:Void->Void;
    var callbackInstalled:Bool = false;
    var notes:Array<PreviewNote> = [];
    var activeNotes:Array<PreviewNote> = [];
    var next:Int = 0;
    var art:ChartNoteArt;
    var artBySkin:Map<String, ChartNoteArt> = new Map();
    var initialSkin:NoteSkin;
    var currentSkin:NoteSkin;
    var skinEvents:Array<ChartEvent> = [];
    var skinEventIndex:Int = 0;
    var previewScrollSpeed:Float = 1;
    var previewStage:String;
    var gameStepMs:Float;
    var tempo:system.TempoMap;
    var splashes:FlxTypedGroup<NoteSplash> = new FlxTypedGroup();
    var splashPool:Array<Array<NoteSplash>> = [[], [], [], []];
    var splashCursor:Array<Int> = [0, 0, 0, 0];
    var splashAvailable:Bool = true;
    var spritePool:Map<String, Array<FlxSprite>> = new Map();
    var hudTimer:Float = 1;
    var syncCountdown:Float = 0;
    var pressedKeys:Array<Bool> = [false,false,false,false];
    var heldKeys:Array<Bool> = [false,false,false,false];
    var confirmedFrame:Array<Bool> = [false,false,false,false,false,false,false,false];
    var opponentBG:FlxSprite;
    var playerBG:FlxSprite;
    var opponentLabel:FlxText;
    var playerLabel:FlxText;
    var middleLayout:Bool = false;
    var heads:FlxTypedGroup<FlxSprite> = new FlxTypedGroup();
    var tails:FlxTypedGroup<FlxSprite> = new FlxTypedGroup();
    var receptors:Array<FlxSprite> = [];
    var receptorWidths:Array<Float> = [];
    var receptorHeights:Array<Float> = [];
    var flash:Array<Float> = [0,0,0,0,0,0,0,0];
    var status:FlxText;
    var stats:FlxText;
    var feedback:FlxText;
    var paused:Bool = false;
    var ended:Bool = false;
    var closing:Bool = false;
    var allowExitKeys:Bool = false;
    var auto:Bool = false;
    var hitCount:Int = 0;
    var missCount:Int = 0;
    var brokenHolds:Int = 0;
    var combo:Int = 0;
    var lastDelta:String = "";
    var speed:Float;
    var receptorY:Float;
    var down:Bool = false;
    var hitWindow:Float = 166.6667;

    public function new(song:SwagSong, vocals:FlxSound, start:Float, onExit:Float->Void) {
        super(0x00000000);
        this.song = song;
        this.vocals = vocals;
        this.startTime = start;
        this.position = start;
        this.onExit = onExit;
    }

    override public function create():Void {
        super.create();
        music = FlxG.sound.music;
        var rawSpeed = Math.isFinite(song.speed) && song.speed > 0 ? song.speed : 1;
        var roundedSpeed = Math.max(0.01, FlxMath.roundDecimal(rawSpeed, 2));
        speed = 0.45 * roundedSpeed;
        gameStepMs = 15000.0 / song.bpm;
        tempo = system.TempoMap.create(song.tempoAutomation, song.bpm);
        hitWindow = Conductor.safeZoneOffset;
        if (!(hitWindow > 0)) hitWindow = 166.6667;
        down = Config.downScroll;
        middleLayout = Config.middleScroll;
        auto = Config.botplay;
        previewStage = ChartNoteArt.resolveStage(song);
        previewScrollSpeed = rawSpeed;
        NoteSkin.beginSession();
        initialSkin = NoteSkin.forSong(song);
        currentSkin = initialSkin;
        art = artFor(currentSkin);
        var previewSkins:Array<NoteSkin> = [initialSkin];
        if (song.events != null) {
            var ordered = [for (i in 0...song.events.length)
                if (song.events[i] != null && Math.isFinite(song.events[i].strumtime) && NoteSkin.isChangeEvent(song.events[i].event))
                    {event:song.events[i], index:i}];
            ordered.sort(function(a,b) {
                var byTime = Reflect.compare(a.event.strumtime, b.event.strumtime);
                return byTime == 0 ? Reflect.compare(a.index,b.index) : byTime;
            });
            skinEvents = [for (entry in ordered) entry.event];
            for (event in skinEvents) {
                var id = NoteSkin.eventSkinId(event);
                if (NoteSkin.isVanilla(id)) {
                    if (!previewSkins.contains(null)) previewSkins.push(null);
                    artFor(null);
                } else if (!NoteSkin.isReset(id)) {
                    var skin = NoteSkin.load(id);
                    if (skin != null && !previewSkins.contains(skin)) {
                        previewSkins.push(skin);
                        artFor(skin);
                    }
                }
            }
        }
        receptorY = down ? FlxG.height - 150 : 50;

        fixed(new FlxSprite().makeGraphic(FlxG.width, FlxG.height, ChartEditorTheme.BG));
        var fieldWidth = Std.int(Note.swagWidth * 4 + 16);
        opponentBG = ChartEditorTheme.box(0, 47, fieldWidth, FlxG.height - 78, 0xFF211E32, ChartEditorTheme.BORDER);
        playerBG = ChartEditorTheme.box(0, 47, fieldWidth, FlxG.height - 78, 0xFF142D34, ChartEditorTheme.BORDER);
        fixed(opponentBG);
        fixed(playerBG);
        var labelY = down ? receptorY - 23 : receptorY + Note.swagWidth + 4;
        opponentLabel = label(0, labelY, fieldWidth, "OPPONENT / " + song.player2, 14, ChartEditorTheme.PURPLE, "center");
        playerLabel = label(0, labelY, fieldWidth, "PLAYER / " + song.player1, 14, ChartEditorTheme.ACCENT, "center");

        // Exactly the same art, scale, animations and raw lane coordinates as PlayState.
        for (lane in 0...8) {
            var direction = lane % 4;
            var arrow = StrumVisuals.create(0, receptorY, direction, previewStage, currentSkin);
            arrow.ID = direction;
            arrow.animation.play("static");
            arrow.updateHitbox();
            receptorWidths.push(currentSkin == null ? arrow.frame.frame.width * arrow.scale.x : Note.swagWidth);
            receptorHeights.push(currentSkin == null ? arrow.frame.frame.height * arrow.scale.y : Note.swagWidth);
            fixed(arrow);
            receptors.push(arrow);
        }
        applyLayout();
        add(tails);
        // Keep receptor frames above sustain bodies; their glow never gets covered
        // by a partially consumed tail.
        for (arrow in receptors) {
            remove(arrow, true);
            add(arrow);
        }
        add(heads);
        for (lane in 0...8) alignStrum(lane);
        add(splashes);

        // Compact preview chrome does not obscure the default gameplay strum positions.
        fixed(ChartEditorTheme.box(0, 0, FlxG.width, 46, ChartEditorTheme.PANEL, 0));
        var title = "CHART PREVIEW / " + song.song;
        if (title.length > 33) title = title.substr(0, 30) + "...";
        label(12, 3, 340, title, 17, ChartEditorTheme.ACCENT).wordWrap = false;
        status = label(350, 4, FlxG.width - 500, "", 13);
        stats = label(350, 23, FlxG.width - 370, "", 13);
        feedback = label(12, 25, 333, "", 13, ChartEditorTheme.MUTED);
        fixed(ChartEditorTheme.box(0, FlxG.height - 30, FlxG.width, 30, ChartEditorTheme.PANEL, 0));
        label(12, FlxG.height - 23, FlxG.width - 24,
            "SPACE Pause   R Restart   TAB Autoplay   M Middle/Both   ESC / ENTER Return", 13, ChartEditorTheme.TEXT, "center");
        var closeButton = ChartEditorTheme.button(FlxG.width - 145, 7, 132, 31, "Back to chart", finish, "primary");
        add(closeButton);

        for (section in song.notes) for (raw in section.sectionNotes) {
            var data:Array<Dynamic> = cast raw;
            var lane = Std.int(data[1]);
            var t:Float = data[0];
            if (lane < 0 || lane >= 8 || !Math.isFinite(t) || t >= music.length) continue;
            var rawLength = Std.parseFloat(Std.string(data[2]));
            var length = Math.isFinite(rawLength) ? Math.max(0, Math.min(rawLength, music.length - t)) : 0;
            var times = SustainMath.segmentTimes(t, length, gameStepMs, tempo);
            var count = times.length;
            var endTime = t + length;
            if (t < startTime && (count == 0 || endTime < startTime)) continue;
            var player = ChartTimeline.playerLane(lane, section.mustHitSection);
            var type:String = data.length > 3 && data[3] != null ? data[3] : "";
            for (skinArt in artBySkin) skinArt.preload(lane, type, count > 0);
            var artKey = (lane % 4) + ":" + type;
            var segments:Array<PreviewSegment> = [];
            for (i in 0...count) {
                var segmentTime = times[i];
                segments.push({time:segmentTime, hit:segmentTime < startTime, missed:false});
            }
            notes.push({
                time: t, endTime: endTime,
                lane: lane % 4 + (player ? 4 : 0), type: type,
                headKey: artKey + ":head", bodyKey: artKey + ":body", capKey: artKey + ":cap",
                head:null, body:null, cap:null, holdStarted:t < startTime,
                capHeight:count > 0 ? art.previewCapHeight(lane, type) : 0,
                segments:segments, firstSegment:0, nextSegment:0,
                ignored: art.isIgnored(lane, type),
                judged: false, hit: false, holdBroken: false, carry: t < startTime
            });
        }
        notes.sort(function(a,b) return Reflect.compare(a.time,b.time));
        // Build graphics before the music starts: no atlas access on a hit.
        for (skin in previewSkins) {
            currentSkin = skin;
            art = artFor(skin);
            warmSprites();
        }
        currentSkin = initialSkin;
        art = artFor(initialSkin);
        warmSplashes();
        previousComplete = music.onComplete;
        music.onComplete = function() {
            ended = true;
            paused = true;
            position = Math.max(0, music.length - 1);
            if (vocals != null) vocals.pause();
        };
        callbackInstalled = true;
        restart();
    }

    function fixed(sprite:FlxSprite):Void {
        sprite.scrollFactor.set();
        add(sprite);
    }

    function label(x:Float, y:Float, width:Float, value:String, size:Int, color:Int = ChartEditorTheme.TEXT, align:String = "left"):FlxText {
        var txt = ChartEditorTheme.text(x, y, width, value, size, color, align);
        fixed(txt);
        return txt;
    }

    function applyLayout():Void {
        var base:Float = middleLayout ? -278 : 48;
        for (lane in 0...8) {
            var right = lane >= 4;
            var x = base + Note.swagWidth * (lane % 4) + 50 + (right ? FlxG.width / 2 : middleLayout ? 310 : 0);
            receptors[lane].setPosition(x, receptorY);
            receptors[lane].visible = right || !middleLayout;
        }
        opponentBG.x = receptors[0].x - 8;
        playerBG.x = receptors[4].x - 8;
        opponentLabel.x = opponentBG.x;
        playerLabel.x = playerBG.x;
        opponentBG.visible = opponentLabel.visible = !middleLayout;
    }

    inline function laneVisible(lane:Int):Bool return lane >= 4 || !middleLayout;

    function skinKey(skin:NoteSkin):String return skin == null ? "@vanilla" : skin.id;

    function artFor(skin:NoteSkin):ChartNoteArt {
        var key = skinKey(skin);
        var found = artBySkin.get(key);
        if (found == null) {
            found = new ChartNoteArt(previewStage, gameStepMs, previewScrollSpeed, skin);
            artBySkin.set(key, found);
        }
        return found;
    }

    function releaseVisuals(note:PreviewNote):Void {
        releaseSprite(note.head, spriteKey(note, 0));
        releaseSprite(note.body, spriteKey(note, 1));
        releaseSprite(note.cap, spriteKey(note, 2));
        note.head = note.body = note.cap = null;
    }

    function acquireVisuals(note:PreviewNote):Void {
        if (!note.judged) note.head = acquireSprite(note, 0);
        if (note.segments.length > 0) {
            note.capHeight = art.previewCapHeight(note.lane % 4, note.type);
            note.body = acquireSprite(note, 1);
            note.cap = acquireSprite(note, 2);
        }
    }

    function switchSkin(skin:NoteSkin):Void {
        if (currentSkin == skin) return;
        for (note in activeNotes) releaseVisuals(note);
        currentSkin = skin;
        art = artFor(skin);
        for (lane in 0...receptors.length) {
            var arrow = receptors[lane];
            StrumVisuals.applySkin(arrow, lane % 4, previewStage, skin);
            // Use the static frame to measure the receptor, then restore its state.
            var anim = arrow.animation.curAnim.name;
            arrow.animation.play("static", true);
            receptorWidths[lane] = skin == null ? arrow.frame.frame.width * arrow.scale.x : Note.swagWidth;
            receptorHeights[lane] = skin == null ? arrow.frame.frame.height * arrow.scale.y : Note.swagWidth;
            arrow.animation.play(anim, true);
            alignStrum(lane);
        }
        for (note in activeNotes) acquireVisuals(note);
    }

    function processSkinEvents():Void {
        while (skinEventIndex < skinEvents.length && skinEvents[skinEventIndex].strumtime <= position) {
            var id = NoteSkin.eventSkinId(skinEvents[skinEventIndex++]);
            if (NoteSkin.isReset(id)) switchSkin(initialSkin);
            else if (NoteSkin.isVanilla(id)) switchSkin(null);
            else {
                var skin = NoteSkin.load(id);
                if (skin != null) switchSkin(skin);
            }
        }
    }

    function spriteKey(note:PreviewNote, part:Int):String {
        return skinKey(currentSkin) + ":" + (part == 0 ? note.headKey : part == 1 ? note.bodyKey : note.capKey);
    }

    function createPreviewSprite(note:PreviewNote, part:Int):FlxSprite {
        var sprite = part == 0 ? art.gameHead(note.lane % 4, note.type)
            : part == 1 ? art.ribbonBody(note.lane % 4, note.type)
            : art.previewCap(note.lane % 4, note.type);
        // These sprites use fixed art frames; they only need to draw, not run update().
        sprite.active = false;
        if (part == 0) heads.add(sprite); else tails.add(sprite);
        return sprite;
    }

    function releaseSprite(sprite:FlxSprite, key:String):Void {
        if (sprite == null) return;
        sprite.visible = false;
        sprite.kill();
        var pool = spritePool.get(key);
        if (pool == null) {
            pool = [];
            spritePool.set(key, pool);
        }
        pool.push(sprite);
    }

    function acquireSprite(note:PreviewNote, part:Int):FlxSprite {
        var key = spriteKey(note, part);
        var pool = spritePool.get(key);
        var sprite = pool != null && pool.length > 0 ? pool.pop() : createPreviewSprite(note, part);
        sprite.revive();
        sprite.active = false;
        sprite.visible = false;
        sprite.alpha = part == 0 ? 1 : 0.6;
        return sprite;
    }

    function warmSprites():Void {
        // Pre-warm the common per-skin/per-direction lanes, but bound memory for huge charts.
        var counts:Map<String, {note:PreviewNote, part:Int, count:Int}> = new Map();
        for (note in notes) {
            var parts = note.segments.length > 0 ? 3 : 1;
            for (part in 0...parts) {
                var amount = 1;
                var key = spriteKey(note, part);
                if (counts.exists(key)) counts.get(key).count += amount;
                else counts.set(key, {note:note, part:part, count:amount});
            }
        }
        for (key in counts.keys()) {
            var entry = counts.get(key);
            var limit = entry.part == 0 ? 14 : 10;
            for (i in 0...Std.int(Math.min(limit, entry.count)))
                releaseSprite(createPreviewSprite(entry.note, entry.part), key);
        }
    }

    function spawn(note:PreviewNote):Void {
        acquireVisuals(note);
        note.firstSegment = 0;
        // A hold can cross the start position. Skip ticks that have passed
        // before the practice cursor while keeping their consumed visual state.
        while (note.firstSegment < note.segments.length
            && note.segments[note.firstSegment].time < position - segmentRetention()) note.firstSegment++;
        note.nextSegment = note.firstSegment;
        activeNotes.push(note);
    }

    inline function segmentRetention():Float return Math.max(hitWindow, 240 / speed);

    function spawnSegments(note:PreviewNote):Void {
        // Logical sustain ticks stay independent of the continuous visual ribbon.
        // Only the nearby ticks need input checks.
        var lookAhead = Math.max(hitWindow, hitWindow * 0.5);
        while (note.nextSegment < note.segments.length && note.segments[note.nextSegment].time <= position + lookAhead)
            note.nextSegment++;
    }

    function removeNote(note:PreviewNote):Void {
        releaseVisuals(note);
        note.firstSegment = note.nextSegment = 0;
    }

    inline function segmentHittable(segment:PreviewSegment):Bool {
        return segment.time > position - hitWindow && segment.time < position + hitWindow * 0.5;
    }

    function judgeSegments(note:PreviewNote):Void {
        for (i in note.firstSegment...note.nextSegment) {
            var segment = note.segments[i];
            if (segment.hit || segment.missed) continue;
            var player = note.lane >= 4;
            if ((!player || auto) ? position >= segment.time : (!note.ignored && heldKeys[note.lane - 4] && segmentHittable(segment))) {
                segment.hit = true;
                note.holdStarted = true;
                if (!note.ignored) confirmLane(note.lane);
            } else if (position - segment.time > hitWindow) {
                segment.missed = true;
                if (player && !auto && !note.ignored && !note.holdBroken) {
                    note.holdBroken = true;
                    brokenHolds++;
                    combo = 0;
                    lastDelta = "HOLD RELEASED";
                }
            }
        }
    }

    inline function receptorCenterX(lane:Int):Float return receptors[lane].x + receptorWidths[lane] / 2;
    inline function receptorCenterY(lane:Int):Float return receptors[lane].y + receptorHeights[lane] / 2;

    /** Render a contiguous ribbon with exact time endpoints and one rounded cap.
        The real per-step sustain judgments above are unchanged; drawing is no
        longer coupled to the mutable animation frame/UV of each Note. */
    function renderHold(note:PreviewNote, visibleLane:Bool):Void {
        if (note.body == null || note.cap == null) return;
        if (!visibleLane) {
            note.body.visible = note.cap.visible = false;
            return;
        }
        var start = ChartHoldGeometry.distance(note.time, position, speed);
        var end = ChartHoldGeometry.distance(note.endTime, position, speed);
        var capStart = ChartHoldGeometry.capStart(start, end, note.capHeight);
        // Travel distance is positive away from the receptor for both scroll modes.
        // Consume a successful hold at its center line, even on the first frame.
        var visibleStart = ChartHoldGeometry.visibleStart(start, note.hit || note.holdStarted || note.lane < 4);
        if (visibleStart >= end) {
            note.body.visible = note.cap.visible = false;
            return;
        }
        var cx = receptorCenterX(note.lane);
        var cy = receptorCenterY(note.lane);
        note.body.alpha = note.cap.alpha = note.holdBroken ? 0.3 : 0.6;
        // Avoid enormous quads for minute-long holds. The body texture can
        // stretch without changing the exact visible endpoint or cap.
        var screenNear = down ? cy - FlxG.height : -cy;
        var screenFar = down ? cy : FlxG.height - cy;
        var bodyFrom = Math.max(visibleStart, screenNear);
        var bodyTo = Math.max(bodyFrom, Math.min(capStart, screenFar));
        art.previewBody(note.body, cx, cy, bodyFrom, bodyTo, down);
        if (end < screenNear || capStart > screenFar) note.cap.visible = false;
        else art.previewEnd(note.cap, note.lane % 4, note.type, cx, cy, capStart, end, Math.max(visibleStart, capStart), down);
    }

    function warmSplashes():Void {
        if (!Config.noteSplashes) return;
        try {
            var atlas = Paths.getSparrowAtlas("noteSplashes");
            // Six prebuilt animated splashes per direction; all share one atlas.
            for (lane in 0...4) for (i in 0...6) {
                var splash = new NoteSplash(0, 0, lane, "noteSplashes", atlas);
                splash.scrollFactor.set();
                splash.kill();
                splashPool[lane].push(splash);
                splashes.add(splash);
            }
        } catch (e:Dynamic) {
            splashAvailable = false;
            Logger.log("Chart preview: note splash asset unavailable: " + e);
        }
    }

    function clearSplashes():Void {
        for (pool in splashPool) for (splash in pool) splash.kill();
        for (i in 0...splashCursor.length) splashCursor[i] = 0;
    }

    function restart():Void {
        music.pause();
        if (vocals != null) vocals.pause();
        for (note in activeNotes) removeNote(note);
        activeNotes.resize(0);
        clearSplashes();
        hudTimer = 1;
        syncCountdown = 0.25;
        for (note in notes) {
            note.judged = note.carry;
            note.hit = note.carry;
            note.holdBroken = false;
            note.holdStarted = note.carry;
            for (segment in note.segments) {
                segment.hit = segment.time < startTime;
                segment.missed = false;
            }
        }
        for (i in 0...flash.length) {
            flash[i] = 0;
            confirmedFrame[i] = false;
            receptors[i].animation.play("static", true);
        }
        next = 0;
        hitCount = missCount = brokenHolds = combo = 0;
        lastDelta = "";
        ended = paused = false;
        position = startTime;
        switchSkin(initialSkin);
        skinEventIndex = 0;
        processSkinEvents();
        music.time = position;
        if (vocals != null && vocals.length > 0) vocals.time = Math.min(position, vocals.length);
        // Prepopulate the initial visible notes while instrumental is still paused.
        spawnUpcoming();
        resumeAudio();
    }

    function spawnUpcoming():Void {
        var lookAhead = FlxG.height / speed + 200;
        while (next < notes.length && notes[next].time <= position + lookAhead) {
            spawn(notes[next]);
            spawnSegments(notes[next]);
            next++;
        }
    }

    function resumeAudio():Void {
        music.play();
        if (vocals != null && song.needsVoices && position < vocals.length) vocals.play();
    }

    function confirmLane(lane:Int):Void {
        flash[lane] = 0.14;
        confirmedFrame[lane] = true;
        receptors[lane].animation.play("confirm", true);
    }

    function addSplash(lane:Int):Void {
        if (!Config.noteSplashes || !splashAvailable || lane < 4) return;
        var direction = lane - 4;
        var pool = splashPool[direction];
        if (pool.length == 0) return;
        // Reuse a free sprite. In very dense bursts reuse the oldest slot rather than allocate.
        var index = splashCursor[direction];
        for (i in 0...pool.length) {
            var candidate = (index + i) % pool.length;
            if (!pool[candidate].exists) {
                index = candidate;
                break;
            }
        }
        splashCursor[direction] = (index + 1) % pool.length;
        pool[index].replayAt(receptors[lane].x, receptors[lane].y);
    }

    function judge(note:PreviewNote, hit:Bool, delta:Float = 0):Void {
        note.judged = true;
        note.hit = hit;
        if (hit && note.segments.length > 0) note.holdStarted = true;
        if (note.ignored) return;
        if (hit) confirmLane(note.lane);
        if (note.lane < 4) return;
        if (hit) {
            hitCount++;
            combo++;
            var diff = Math.abs(delta);
            var rating = diff > hitWindow * 0.9 ? "SHIT"
                : diff > hitWindow * 0.75 ? "BAD"
                : diff > hitWindow * 0.2 ? "GOOD" : "SICK";
            if (rating == "SICK") addSplash(note.lane);
            lastDelta = rating + "   " + (delta >= 0 ? "+" : "") + Math.round(delta) + " ms";
        } else {
            missCount++;
            combo = 0;
            lastDelta = "MISS";
        }
    }

    function updateStrumVisual(lane:Int, pressed:Bool, held:Bool, elapsed:Float):Void {
        if (paused || ended) return;
        var arrow = receptors[lane];
        flash[lane] = Math.max(0, flash[lane] - elapsed);
        if (confirmedFrame[lane]) return;
        var current = arrow.animation.curAnim == null ? "" : arrow.animation.curAnim.name;
        var target = current;
        if (lane >= 4 && !auto) {
            // Like gameplay: press -> pressed; successful note -> confirm until release.
            if (pressed) target = "pressed";
            else if (!held) target = "static";
            else if (current == "static" || current == "") target = "pressed";
        } else if (flash[lane] <= 0) target = "static";
        if (target != current) arrow.animation.play(target, true);
    }

    function alignStrum(lane:Int):Void {
        var arrow = receptors[lane];
        if (arrow.frame == null) return;
        // Keep the visual center of every static/pressed/confirm frame fixed.
        // Sparrow frameWidth/offset are source pixels; scale them exactly once.
        var frame = arrow.frame;
        arrow.origin.set(0, 0);
        arrow.offset.set(ChartHoldGeometry.centerOffset(frame.offset.x, frame.frame.width, arrow.scale.x) - receptorWidths[lane] / 2,
            ChartHoldGeometry.centerOffset(frame.offset.y, frame.frame.height, arrow.scale.y) - receptorHeights[lane] / 2);
    }

    override public function update(elapsed:Float):Void {
        if (closing) return;
        for (i in 0...confirmedFrame.length) confirmedFrame[i] = false;
        var keys = FlxG.keys.justPressed;
        if (!FlxG.keys.pressed.ENTER && !FlxG.keys.pressed.ESCAPE) allowExitKeys = true;
        if (allowExitKeys && (keys.ESCAPE || keys.ENTER)) { finish(); return; }
        if (keys.R) restart();
        if (keys.TAB) auto = !auto;
        if (keys.M) {
            middleLayout = !middleLayout;
            clearSplashes();
            applyLayout();
        }
        if (keys.SPACE && !ended) {
            paused = !paused;
            if (paused) {
                music.pause();
                if (vocals != null) vocals.pause();
            } else {
                if (vocals != null && vocals.length > 0) vocals.time = Math.min(position, vocals.length);
                resumeAudio();
            }
        }
        if (!paused && !ended) {
            position = music.time;
            syncCountdown -= elapsed;
            if (syncCountdown <= 0) {
                syncCountdown = 0.25;
                // Audio seeks can hitch on native targets; resync periodically, not on every frame.
                if (song.needsVoices && vocals != null && position < vocals.length
                    && (Math.abs(vocals.time - position) > 100 || !vocals.playing)) {
                    vocals.time = position;
                    if (!vocals.playing) vocals.play();
                }
            }
        }

        processSkinEvents();
        spawnUpcoming();
        var c = PlayerSettings.player1.controls;
        pressedKeys[0] = c.LEFT_P; pressedKeys[1] = c.DOWN_P;
        pressedKeys[2] = c.UP_P; pressedKeys[3] = c.RIGHT_P;
        heldKeys[0] = c.LEFT; heldKeys[1] = c.DOWN;
        heldKeys[2] = c.UP; heldKeys[3] = c.RIGHT;
        if (!paused && !ended) {
            for (lane in 0...4) if (!auto && pressedKeys[lane]) {
                var best:PreviewNote = null;
                // Gameplay prioritizes the earliest eligible note on the lane, not the nearest.
                for (note in activeNotes) if (!note.judged && note.lane == lane + 4) {
                    if (Math.abs(position - note.time) < hitWindow && (best == null || note.time < best.time)) best = note;
                }
                if (best != null) {
                    judge(best, true, position - best.time);
                    // PlayState removes almost-identical simultaneous hits on the same lane.
                    for (note in activeNotes) if (note != best && !note.judged && note.lane == best.lane
                        && Math.abs(note.time - best.time) < 10 && Math.abs(position - note.time) < hitWindow) {
                        note.judged = true;
                        note.hit = true;
                    }
                } else if (!Config.ghostTapping) {
                    var regrab = false;
                    for (note in activeNotes) {
                        if (note.lane == lane + 4 && note.segments.length > 0 && position >= note.time - hitWindow
                            && position <= note.endTime + hitWindow && !note.ignored) {
                            regrab = true;
                            break;
                        }
                    }
                    if (!regrab) {
                        missCount++;
                        combo = 0;
                        lastDelta = "EXTRA PRESS";
                    }
                }
            }
            for (note in activeNotes) if (!note.judged) {
                if (position >= note.time && (note.lane < 4 || auto))
                    judge(note, true);
                else if (position - note.time > hitWindow)
                    judge(note, false);
            }
            for (note in activeNotes) {
                spawnSegments(note);
                judgeSegments(note);
            }
        }

        for (lane in 0...8)
            updateStrumVisual(lane, lane >= 4 && !auto && pressedKeys[lane - 4],
                lane >= 4 && !auto && heldKeys[lane - 4], elapsed);

        // Compact this array in place. No per-frame temporary arrays or destruction on hits.
        var write = 0;
        for (i in 0...activeNotes.length) {
            var note = activeNotes[i];
            if (note.judged && position >= note.endTime + segmentRetention()) {
                removeNote(note);
                continue;
            }
            var visibleLane = laneVisible(note.lane);
            if (note.head != null) {
                if (note.judged) {
                    releaseSprite(note.head, spriteKey(note, 0));
                    note.head = null;
                } else {
                    note.head.visible = visibleLane;
                    if (visibleLane) ChartNoteArt.centerPreviewHead(note.head, receptorCenterX(note.lane),
                        receptorCenterY(note.lane) + ChartHoldGeometry.distance(note.time, position, speed) * (down ? -1 : 1));
                }
            }
            while (note.firstSegment < note.nextSegment
                && position - note.segments[note.firstSegment].time > segmentRetention()) note.firstSegment++;
            renderHold(note, visibleLane);
            activeNotes[write++] = note;
        }
        activeNotes.resize(write);

        // Dynamic text rasterization is throttled; timing and arrow logic still run every frame.
        hudTimer += elapsed;
        if (hudTimer >= 0.1) {
            hudTimer = 0;
            var stateText = format(position) + " / " + format(music.length)
                + "   START " + format(startTime) + "   " + (ended ? "FINISHED" : paused ? "PAUSED" : auto ? "AUTOPLAY" : "LIVE");
            var statsText = "HITS " + hitCount + "    MISSES " + missCount + "    HOLD DROPS " + brokenHolds + "    COMBO " + combo;
            var hitText = lastDelta == "" ? (middleLayout ? "MIDDLESCROLL" : "BOTH SIDES") + " / " + (down ? "DOWN" : "UP") : lastDelta;
            if (status.text != stateText) status.text = stateText;
            if (stats.text != statsText) stats.text = statsText;
            if (feedback.text != hitText) feedback.text = hitText;
        }
        super.update(elapsed);
        for (lane in 0...8) alignStrum(lane);
    }

    static function format(ms:Float):String {
        var seconds = Std.int(Math.max(0, ms) / 1000);
        return StringTools.lpad(Std.string(Std.int(seconds / 60)), "0", 2) + ":"
            + StringTools.lpad(Std.string(seconds % 60), "0", 2) + "."
            + StringTools.lpad(Std.string(Std.int(Math.max(0, ms) / 10) % 100), "0", 2);
    }

    function restoreAudio():Void {
        if (!callbackInstalled) return;
        callbackInstalled = false;
        if (music != null) {
            music.pause();
            music.onComplete = previousComplete;
        }
        if (vocals != null) vocals.pause();
    }

    public function stopAudio():Void {
        restoreAudio();
    }

    function finish():Void {
        if (closing) return;
        closing = true;
        restoreAudio();
        if (onExit != null) onExit(position);
        onExit = null;
        close();
    }

    override public function destroy():Void {
        restoreAudio();
        for (skinArt in artBySkin) skinArt.destroy();
        artBySkin.clear();
        super.destroy();
    }
}
