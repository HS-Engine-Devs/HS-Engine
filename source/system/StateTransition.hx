package system;

import flixel.FlxG;
import flixel.FlxState;
import openfl.Lib;
import openfl.display.Sprite;
import openfl.events.Event;
import states.TitleState;

/**
 * Window-space curtain above FlxGame. It survives camera/state destruction, so
 * chained state switches never expose an intermediate title or a loading frame.
 */
class StateTransition extends Sprite
{
    static var instance:StateTransition;
    static inline var IDLE:Int = 0;
    static inline var CLOSING:Int = 1;
    static inline var COVERED:Int = 2;
    static inline var SETTLING:Int = 3;
    static inline var OPENING:Int = 4;
    // Gameplay keeps its existing timing. Menu navigation is deliberately slower.
    public static inline var CLOSE_SECONDS:Float = 0.65;
    public static inline var OPEN_SECONDS:Float = 0.75;
    public static inline var MENU_CLOSE_SECONDS:Float = 1.10;
    public static inline var MENU_OPEN_SECONDS:Float = 1.20;
    static inline var ROUTE_TIMEOUT:Float = 6.0;
    static inline var FADE_COLOR:Int = 0x000000;

    var phase:Int = IDLE;
    var age:Float = 0;
    var lastTick:Int = 0;
    var settleFrames:Int = 0;
    var pending:Void->Void;
    var pendingGameplay:Bool = false;
    var closingSeconds:Float = MENU_CLOSE_SECONDS;
    var openingSeconds:Float = MENU_OPEN_SECONDS;
    var fallback:Void->Void;
    var previous:FlxState;
    var previousStateName:String = "<boot>";
    var switchStartedAt:Int = 0;

    static function stateName(state:FlxState):String {
        return state == null ? "<boot>" : Type.getClassName(Type.getClass(state));
    }
    var rawSwitch:Bool = false;
    var solidCover:Bool = false;
    var coverWidth:Int = -1;
    var coverHeight:Int = -1;

    public static function install(parent:Sprite):Void
    {
        if (instance != null) return;
        instance = new StateTransition();
        parent.addChild(instance);
        FlxG.signals.preStateSwitch.add(instance.beforeSwitch);
        FlxG.signals.postStateSwitch.add(instance.afterSwitch);
        Logger.debug("Global state transition installed");
    }

    public static function run(action:Void->Void, ?onTimeout:Void->Void, allowCovered:Bool = false, gameplay:Bool = false):Void
    {
        if (instance == null) {
            action();
            return;
        }
        instance.begin(action, onTimeout, allowCovered, gameplay);
    }

    public static function switchTo(next:FlxState):Void
    {
        run(function() FlxG.switchState(next), null, true, isGameplayState(next));
    }

    /** Input and countdown guards for an active fade/state change. */
    public static function isBusy():Bool
    {
        return instance != null && instance.phase != IDLE;
    }

    /** Existing cutscenes may already have faded to black (e.g. game over). */
    public static function fromBlack(action:Void->Void):Void
    {
        if (instance == null) {
            action();
            return;
        }
        instance.pending = null;
        instance.fallback = null;
        instance.phase = COVERED;
        instance.age = 0;
        instance.lastTick = Lib.getTimer();
        instance.cover();
        instance.execute(action);
    }

    static function isGameplayState(state:FlxState):Bool
    {
        return Std.isOfType(state, states.PlayState) || Std.isOfType(state, states.LoadingState);
    }

    static function hiddenTitle():Bool
    {
        var title = Std.downcast(FlxG.state, TitleState);
        return title != null && title.autoMenu;
    }

    function new()
    {
        super();
        mouseEnabled = false;
        mouseChildren = false;
        visible = false;
        lastTick = Lib.getTimer();
        addEventListener(Event.ENTER_FRAME, tick);
    }

    function begin(action:Void->Void, onTimeout:Void->Void, allowCovered:Bool, gameplay:Bool):Void
    {
        if (phase == CLOSING) return;
        if (phase == OPENING) {
            if (pending == null) {
                pending = action;
                pendingGameplay = gameplay;
                fallback = onTimeout;
            }
            return;
        }
        if (phase == COVERED || phase == SETTLING) {
            if (!allowCovered && !hiddenTitle()) return;
            if (onTimeout != null) fallback = onTimeout;
            phase = COVERED;
            age = 0;
            cover();
            execute(action);
            return;
        }

        pending = action;
        pendingGameplay = gameplay;
        fallback = onTimeout;
        closingSeconds = gameplay ? CLOSE_SECONDS : MENU_CLOSE_SECONDS;
        phase = CLOSING;
        age = 0;
        lastTick = Lib.getTimer();
        visible = true;
        drawClosing(0);
    }

    function execute(action:Void->Void):Void
    {
        if (action == null) return;
        try {
            action();
        } catch (error:Dynamic) {
            Logger.error("State transition failed: " + error);
            recover();
        }
    }

    function beforeSwitch():Void
    {
        previous = FlxG.state;
        previousStateName = stateName(previous);
        switchStartedAt = Lib.getTimer();
        Logger.debug("Leaving state " + previousStateName);
        rawSwitch = phase == IDLE || phase == OPENING;
        pending = null;
        phase = COVERED;
        age = 0;
        lastTick = Lib.getTimer();
        cover();

        // HaxeFlixel can copy the outgoing main camera's background when
        // resetting cameras. Restore the neutral default only after the
        // old editor is covered, before the next state's camera is created.
        // Never override colors chosen by the incoming mod/menu state.
        if (previousStateName != null && StringTools.startsWith(previousStateName, "states.editors.")
            && FlxG.camera != null) {
            FlxG.camera.bgColor = 0xFF000000;
        }
    }

    function afterSwitch():Void
    {
        age = 0;
        lastTick = Lib.getTimer();
        Logger.success("State ready: " + previousStateName + " -> " + stateName(FlxG.state)
            + " (" + Std.int(Math.max(0,lastTick-switchStartedAt)) + " ms)");

        // The temporary TitleState must never be exposed, including when a mod
        // uses a timer or FlxG.switchState instead of the HScript helper.
        if (hiddenTitle()) {
            Logger.debug("Hidden TitleState route; retaining black transition until the menu opens");
            phase = COVERED;
            cover();
            previous = null;
            return;
        }

        // Do not fade the initial boot. All later states, including raw
        // PlayState/LoadingState switches, reveal from black.
        if (rawSwitch && previous == null) {
            previous = null;
            finish();
            return;
        }
        previous = null;
        fallback = null;
        openingSeconds = isGameplayState(FlxG.state) ? OPEN_SECONDS : MENU_OPEN_SECONDS;
        phase = SETTLING;
        settleFrames = 2;
        cover();
    }

    function tick(event:Event):Void
    {
        var now = Lib.getTimer();
        var dt = Math.max(0, Math.min(0.10, (now - lastTick) / 1000.0));
        lastTick = now;
        if (phase == IDLE || stage == null) return;

        age += dt;
        switch (phase) {
            case CLOSING:
                drawClosing(Math.min(1, age / closingSeconds));
                if (age >= closingSeconds) {
                    var action = pending;
                    pending = null;
                    phase = COVERED;
                    age = 0;
                    cover();
                    execute(action);
                }
            case COVERED:
                cover();
                if (age >= ROUTE_TIMEOUT) recover();
            case SETTLING:
                cover();
                // Chart seek rebuilds history over several frames. Keep the
                // curtain black until scripts/events and the HUD are ready.
                var game = Std.downcast(FlxG.state, states.PlayState);
                if (game != null && game.isPreparingChartSeek()) return;
                settleFrames--;
                if (settleFrames <= 0) {
                    phase = OPENING;
                    age = 0;
                }
            case OPENING:
                drawOpening(Math.min(1, age / openingSeconds));
                if (age >= openingSeconds) {
                    var next = pending;
                    var nextFallback = fallback;
                    var nextGameplay = pendingGameplay;
                    finish();
                    if (next != null) begin(next, nextFallback, false, nextGameplay);
                }
            default:
        }
    }

    function recover():Void
    {
        var action = fallback;
        pending = null;
        fallback = null;
        age = 0;
        if (action != null) {
            Logger.warn("Transition recovery: invoking fallback route");
            execute(action);
        } else if (hiddenTitle()) {
            Logger.warn("Hidden menu route timed out; using the default menu");
            FlxG.switchState(new states.MainMenuState());
        } else {
            // A script that did not actually switch must not leave the window black.
            Logger.warn("Transition recovery: revealing " + stateName(FlxG.state));
            openingSeconds = isGameplayState(FlxG.state) ? OPEN_SECONDS : MENU_OPEN_SECONDS;
            phase = OPENING;
        }
    }

    function finish():Void
    {
        phase = IDLE;
        age = 0;
        pending = null;
        fallback = null;
        graphics.clear();
        solidCover = false;
        visible = false;
    }

    function cover():Void
    {
        if (stage == null) return;
        visible = true;
        alpha = 1;
        if (solidCover && coverWidth == stage.stageWidth && coverHeight == stage.stageHeight) return;
        solidCover = true;
        coverWidth = stage.stageWidth;
        coverHeight = stage.stageHeight;
        graphics.clear();
        graphics.beginFill(FADE_COLOR);
        graphics.drawRect(0, 0, coverWidth, coverHeight);
        graphics.endFill();
    }

    static inline function ease(t:Float):Float
    {
        return t * t * (3 - 2 * t);
    }

    function drawClosing(t:Float):Void
    {
        drawFade(ease(t));
    }

    function drawOpening(t:Float):Void
    {
        drawFade(1 - ease(t));
    }

    /** One cached, full-window black rectangle. Only its opacity changes. */
    function drawFade(amount:Float):Void
    {
        cover();
        alpha = Math.max(0, Math.min(1, amount));
    }
}
