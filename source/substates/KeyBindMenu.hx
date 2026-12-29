package substates;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxSubState;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.graphics.frames.FlxFrame;
import flixel.input.keyboard.FlxKey;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import game.OptionValueAlphabet;
import system.StageAssets;
import system.KeyBindRules;

using StringTools;

/** Controls uses the same pink Options theme and actual gameplay noteskin.
    Edits stay in a working copy until BACKSPACE saves and returns to Options. */
class KeyBindMenu extends FlxSubState
{
    static inline var OPTIONS_PINK:Int = 0xFFEA71FD;
    static inline var PLUM:Int = 0xFF492746;
    static inline var ACTIVE_PLUM:Int = 0xFF673C70;
    static inline var KEY_BG:Int = 0xFF301D36;
    static inline var ACCENT:Int = 0xFF80D6FF;
    static inline var WAITING:Int = 0xFFFFDEA5;
    static inline var WHITE:Int = 0xFFFFFFFF;
    static inline var MUTED:Int = 0xFFE5CFEA;
    static inline var ERROR:Int = 0xFFFFADAD;

    var keys:Array<String> = [];
    var originalKeys:Array<String> = [];
    var selected:Int = 0;
    var waitingForKey:Bool = false;
    var inputReady:Bool = false;
    var captureReady:Bool = false;
    var leaving:Bool = false;
    var resetKey:String = "R";

    var atlas:FlxAtlasFrames;
    var noteAtlas:FlxAtlasFrames;
    static var notePrefixes:Array<String> = ["purple0", "blue0", "green0", "red0"];
    var boldGlyphs:Map<String, FlxFrame>;
    var regularGlyphs:Map<String, FlxFrame>;
    var cards:Array<BindCard> = [];
    var highlight:FlxSprite;
    var highlightTarget:Float = 0;
    var statusText:FlxText;
    var hintText:FlxText;
    var secondaryHint:FlxText;
    var savedFlag:FlxText;
    var notice:Float = 0;
    var cardWidth:Float;
    var cardHeight:Float;
    var cardTop:Float;

    override function create():Void
    {
        super.create();
        persistentUpdate = true;

        if (Config.keyBinds != null && Config.keyBinds.length > 4)
            resetKey = Config.keyBinds[4];

        // Keep the save fields already consumed by Controls.loadKeyBinds().
        var save = FlxG.save.data;
        originalKeys = [readSavedKey(save.leftBind), readSavedKey(save.downBind),
            readSavedKey(save.upBind), readSavedKey(save.rightBind)];
        keys = KeyBindRules.normalize(originalKeys, isKnownKey, resetKey);

        buildUI();
        refreshCards();
        highlight.x = highlightTarget;
        if (hasChanges()) showNotice("Invalid or conflicting saved bindings were repaired. BACKSPACE to save.", WAITING, 4);
        if (noteAtlas == null) showNotice("NOTE_assets PNG/XML missing or invalid. Check the noteskin.", ERROR, 5);
        Logger.info("Controls menu opened: " + keys.join("-"));
    }

    function readSavedKey(value:Dynamic):String
        return Std.isOfType(value, String) ? cast value : "";

    function isKnownKey(key:String):Bool
        return FlxKey.fromStringMap.exists(key);

    function fixed(sprite:FlxSprite):FlxSprite
    {
        sprite.scrollFactor.set();
        add(sprite);
        return sprite;
    }

    function rect(x:Float, y:Float, w:Float, h:Float, color:Int):FlxSprite
    {
        var sprite = new FlxSprite(x, y).makeGraphic(Std.int(Math.max(1, w)), Std.int(Math.max(1, h)), WHITE);
        sprite.color = color;
        return fixed(sprite);
    }

    function vcr(x:Float, y:Float, w:Float, value:String, size:Int, color:Int = WHITE):FlxText
    {
        var text = new FlxText(x, y, w, value, size);
        text.setFormat(Paths.font("vcr.ttf"), size, color, CENTER, FlxTextBorderStyle.OUTLINE, 0xFF301936);
        text.borderSize = 1.5;
        text.scrollFactor.set();
        add(text);
        return text;
    }

    function alphabet(value:String, width:Float, height:Float, bold:Bool):OptionValueAlphabet
    {
        var label = new OptionValueAlphabet(atlas, bold ? boldGlyphs : regularGlyphs, value, 16, width, height);
        label.scrollFactor.set();
        add(label);
        return label;
    }

    inline function centerLabel(label:OptionValueAlphabet, cx:Float, cy:Float):Void
        label.setPosition(cx - label.contentWidth / 2, cy - label.contentHeight / 2);

    static function hasPrefix(frames:FlxAtlasFrames, prefix:String):Bool
    {
        if (frames == null) return false;
        for (frame in frames.frames)
            if (frame.name != null && frame.name.startsWith(prefix)) return true;
        return false;
    }

    function loadNoteAtlas():FlxAtlasFrames
    {
        // Options may be opened before any song has selected an asset library.
        // Resolve the complete PNG/XML pair (including mods and shared assets)
        // instead of relying on the current stage's library.
        for (key in ["NOTE_assets", "shared:NOTE_assets", "preload:NOTE_assets"]) {
            try {
                var frames = StageAssets.atlas(key);
                var usable = frames != null;
                for (i in 0...4) {
                    var direction = KeyBindRules.directions[i];
                    if (!hasPrefix(frames, notePrefixes[i]) && !hasPrefix(frames, "arrow" + direction))
                        usable = false;
                    if (!hasPrefix(frames, direction.toLowerCase() + " confirm"))
                        usable = false;
                }
                if (usable) {
                    Logger.info("Controls noteskin loaded: " + key);
                    return frames;
                }
                Logger.warn("Controls noteskin has missing arrow frames: " + key);
            } catch (error:Dynamic) {
                Logger.warn("Controls noteskin " + key + ": " + error);
            }
        }
        Logger.error("Controls could not load NOTE_assets from mods or base asset libraries.");
        return null;
    }

    function buildUI():Void
    {
        var w = FlxG.width;
        var h = FlxG.height;
        var bg = new FlxSprite().loadGraphic(Paths.image("menuDesat"));
        bg.color = OPTIONS_PINK;
        bg.setGraphicSize(w, h);
        bg.updateHitbox();
        bg.antialiasing = true;
        fixed(bg);
        // Same art and colour as Options, with enough contrast behind the notes.
        rect(0, 0, w, h, 0xFF341E42).alpha = 0.22;

        atlas = Paths.getSparrowAtlas("alphabet");
        boldGlyphs = OptionValueAlphabet.buildGlyphMap(atlas, true);
        regularGlyphs = OptionValueAlphabet.buildGlyphMap(atlas);

        var header = alphabet("CONTROLS", w * 0.66, 58, true);
        centerLabel(header, w / 2, h * 0.105);
        vcr(0, h * 0.17, w, "KEY BINDINGS", 18, MUTED);

        var gap = Math.min(20, w * 0.015);
        var totalWidth = Math.min(1060, w - 80);
        cardWidth = (totalWidth - gap * 3) / 4;
        cardHeight = Math.min(312, h * 0.45);
        cardTop = h * 0.265;
        var startX = (w - totalWidth) / 2;

        // A single sliding edge makes the selected card obvious without moving
        // or rebuilding the glyphs/notes themselves.
        highlight = rect(startX - 4, cardTop - 4, cardWidth + 8, cardHeight + 8, ACCENT);
        highlight.alpha = 0.9;

        noteAtlas = loadNoteAtlas();
        for (i in 0...4) {
            var x = startX + i * (cardWidth + gap);
            var cx = x + cardWidth / 2;
            var panel = rect(x, cardTop, cardWidth, cardHeight, PLUM);
            var cap = rect(x + 16, cardTop + cardHeight * 0.70, cardWidth - 32, cardHeight * 0.23, KEY_BG);
            var direction = alphabet(KeyBindRules.directions[i], cardWidth - 24, 34, true);
            centerLabel(direction, cx, cardTop + cardHeight * 0.13);

            var arrow = new FlxSprite();
            var idle = "noteIdle";
            if (noteAtlas != null) {
                arrow.frames = noteAtlas;
                arrow.antialiasing = true;
                var dir = KeyBindRules.directions[i];
                // Same prefixes as gameplay Note and StrumVisuals.
                var idlePrefix = hasPrefix(noteAtlas, notePrefixes[i]) ? notePrefixes[i] : "arrow" + dir;
                arrow.animation.addByPrefix(idle, idlePrefix, 24, false);
                arrow.animation.addByPrefix("confirm", dir.toLowerCase() + " confirm", 24, false);
                arrow.animation.play(idle, true);
                var size = Math.min(110, Math.min(cardWidth * 0.55, cardHeight * 0.35));
                var frame = arrow.frame;
                if (arrow.animation.curAnim != null && frame != null) {
                    var fit = size / Math.max(1, Math.max(frame.frame.width, frame.frame.height));
                    arrow.scale.set(fit, fit);
                    arrow.updateHitbox();
                } else {
                    arrow.visible = false;
                    Logger.warn("Controls could not display arrow: " + dir);
                }
            } else {
                // Don't show the tiny default Flixel graphic if the atlas is absent.
                arrow.visible = false;
            }
            fixed(arrow);

            var value = alphabet("", cardWidth - 48, 44, false);
            var card:BindCard = {
                x: x, centerX: cx, centerY: cardTop + cardHeight * 0.43,
                panel: panel, cap: cap, direction: direction, value: value,
                arrow: arrow, idle: idle, pressed: false, pulse: 0
            };
            cards.push(card);
            alignArrow(card);
        }

        statusText = vcr(38, h * 0.765, w - 76, "", 23);
        savedFlag = vcr(38, h * 0.82, w - 76, "", 15, MUTED);
        hintText = vcr(28, h - 78, w - 56, "", 18);
        secondaryHint = vcr(28, h - 48, w - 56, "", 16, MUTED);
    }

    function alignArrow(card:BindCard):Void
    {
        var arrow = card.arrow;
        if (!arrow.visible || arrow.frame == null) return;
        // The confirmation frames have different source bounds. Center their
        // visible rectangles at exactly the same point as the idle note.
        var f = arrow.frame;
        arrow.origin.set(0, 0);
        arrow.offset.set((f.offset.x + f.frame.width / 2) * arrow.scale.x,
            (f.offset.y + f.frame.height / 2) * arrow.scale.y);
        arrow.setPosition(card.centerX, card.centerY);
    }

    function refreshCards():Void
    {
        for (i in 0...cards.length) {
            var card = cards[i];
            var focus = i == selected;
            var capture = focus && waitingForKey;
            card.panel.color = focus ? ACTIVE_PLUM : PLUM;
            card.cap.color = capture ? 0xFF69503E : KEY_BG;
            card.direction.alpha = focus ? 1 : 0.68;
            card.value.color = capture ? WAITING : focus ? ACCENT : WHITE;
            card.value.changeText(capture ? "?" : KeyBindRules.display(keys[i]));
            centerLabel(card.value, card.centerX, card.cap.y + card.cap.height / 2);
            card.arrow.alpha = focus || card.pressed ? 1 : 0.79;
        }
        highlightTarget = cards[selected].x - 4;
        highlight.color = waitingForKey ? WAITING : ACCENT;
        if (waitingForKey) {
            hintText.text = "PRESS A NEW KEY";
            secondaryHint.text = "ESC  Cancel     |     ENTER  Default for this direction";
        } else {
            hintText.text = "ARROWS  Select     |     ENTER  Change     |     BACKSPACE  Save and back";
            secondaryHint.text = "ESC  Reset defaults     |     Test assigned non-arrow keys";
        }
        savedFlag.text = hasChanges() ? "UNSAVED CHANGES" : "";
        if (notice <= 0) defaultStatus();
    }

    function defaultStatus():Void
    {
        statusText.color = waitingForKey ? WAITING : WHITE;
        statusText.text = waitingForKey
            ? (captureReady ? "Press a key for " : "Release all keys to change ") + KeyBindRules.directions[selected]
            : KeyBindRules.directions[selected] + "  /  " + KeyBindRules.display(keys[selected]);
    }

    function showNotice(message:String, color:Int, seconds:Float = 2):Void
    {
        notice = seconds;
        statusText.text = message;
        statusText.color = color;
    }

    function hasChanges():Bool
    {
        for (i in 0...keys.length)
            if (originalKeys[i] != keys[i]) return true;
        return false;
    }

    function changeSelection(delta:Int):Void
    {
        selected = (selected + delta + 4) % 4;
        notice = 0;
        refreshCards();
        FlxG.sound.play(Paths.sound("scrollMenu"), 0.65);
    }

    function beginCapture():Void
    {
        waitingForKey = true;
        captureReady = false;
        notice = 0;
        refreshCards();
    }

    function cancelCapture():Void
    {
        waitingForKey = false;
        captureReady = false;
        notice = 0;
        refreshCards();
        showNotice("Binding unchanged.", MUTED, 1.3);
    }

    function captureKey(key:String):Void
    {
        key = KeyBindRules.clean(key);
        var problem = KeyBindRules.problem(keys, selected, key, isKnownKey, resetKey);
        if (problem != "") {
            showNotice(problem, ERROR, 2.4);
            // Stay in the editor: invalid keys never overwrite the existing bind.
            return;
        }
        keys[selected] = key;
        waitingForKey = false;
        captureReady = false;
        // Do not immediately treat the captured key as a navigation key.
        inputReady = false;
        notice = 0;
        cards[selected].pulse = 0.18;
        refreshCards();
        showNotice(KeyBindRules.directions[selected] + " set to " + KeyBindRules.display(key), ACCENT, 1.6);
        FlxG.sound.play(Paths.sound("confirmMenu"), 0.6);
    }

    function resetKeys():Void
    {
        keys = KeyBindRules.normalize(KeyBindRules.defaults.copy(), isKnownKey, resetKey);
        notice = 0;
        refreshCards();
        showNotice("Default bindings restored. BACKSPACE to save.", ACCENT, 2);
        FlxG.sound.play(Paths.sound('cancelMenu'));
    }

    function saveAndExit():Void
    {
        if (leaving) return;
        if (hasChanges()) {
            FlxG.save.data.leftBind = keys[0];
            FlxG.save.data.downBind = keys[1];
            FlxG.save.data.upBind = keys[2];
            FlxG.save.data.rightBind = keys[3];
            if (!FlxG.save.flush()) {
                Logger.warn("Key binding save failed; staying in Controls.");
                showNotice("Could not save controls. Press BACKSPACE to retry.", ERROR, 4);
                return;
            }
            if (PlayerSettings.player1 != null)
                PlayerSettings.player1.controls.loadKeyBinds();
            Logger.info("Key bindings saved: " + keys.join("-"));
        }
        leaving = true;
        // FlxG.sound.play(Paths.sound('cancelMenu'));
        close();
    }

    function updatePreview(elapsed:Float):Void
    {
        for (i in 0...cards.length) {
            var card = cards[i];
            if (!card.arrow.visible) continue;
            // The four cursor keys navigate this menu, even if one of them
            // is also the assigned gameplay bind. Only an actual non-arrow
            // binding can trigger a live preview; captureKey supplies the
            // brief confirmation pulse after a successful assignment.
            var bind = keys[i];
            var pressed = inputReady && !waitingForKey
                && KeyBindRules.directions.indexOf(bind) == -1
                && FlxG.keys.anyPressed([FlxKey.fromString(bind)]);
            var newPress = pressed && !card.pressed;
            card.pressed = pressed;
            card.pulse = Math.max(0, card.pulse - elapsed);
            var animate = pressed || card.pulse > 0;
            var anim = animate && card.arrow.animation.getByName("confirm") != null ? "confirm" : card.idle;
            if (card.arrow.animation.curAnim == null || card.arrow.animation.curAnim.name != anim || newPress)
                card.arrow.animation.play(anim, newPress);
            card.arrow.alpha = i == selected || animate ? 1 : 0.79;
            alignArrow(card);
        }
    }

    override function update(elapsed:Float):Void
    {
        super.update(elapsed);
        if (leaving) return;

        if (notice > 0) {
            notice = Math.max(0, notice - elapsed);
            if (notice == 0) defaultStatus();
        }
        highlight.x += (highlightTarget - highlight.x) * (1 - Math.exp(-19 * elapsed));
        updatePreview(elapsed);

        var pressed = FlxG.keys.justPressed;
        if (!inputReady) {
            // Ignore the key that opened Controls, or was just captured.
            if (!FlxG.keys.pressed.ANY) inputReady = true;
            return;
        }

        if (waitingForKey) {
            if (pressed.ESCAPE) { cancelCapture(); inputReady = false; return; }
            if (!captureReady) {
                if (!FlxG.keys.pressed.ANY) {
                    captureReady = true;
                    defaultStatus();
                }
                return;
            }
            if (pressed.ENTER) {
                captureKey(KeyBindRules.defaults[selected]);
            } else if (pressed.ANY) {
                // Capture only a fresh key, not the first key held down.
                var id = FlxG.keys.firstJustPressed();
                if (id != FlxKey.NONE) {
                    var key = FlxKey.toStringMap.get(id);
                    if (key != null) captureKey(key);
                    else showNotice("Unknown key. Try another one.", ERROR, 2.4);
                }
            }
            return;
        }

        if (pressed.BACKSPACE) { saveAndExit(); return; }
        if (pressed.ESCAPE) { resetKeys(); return; }
        if (pressed.LEFT || pressed.UP) changeSelection(-1);
        else if (pressed.RIGHT || pressed.DOWN) changeSelection(1);
        else if (pressed.ENTER) beginCapture();
    }
}

private typedef BindCard = {
    var x:Float;
    var centerX:Float;
    var centerY:Float;
    var panel:FlxSprite;
    var cap:FlxSprite;
    var direction:OptionValueAlphabet;
    var value:OptionValueAlphabet;
    var arrow:FlxSprite;
    var idle:String;
    var pressed:Bool;
    var pulse:Float;
}
