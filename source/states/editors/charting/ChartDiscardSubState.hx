package states.editors.charting;

import flixel.FlxG;
import flixel.FlxSubState;
import states.editors.charting.ChartEditorTheme as Theme;

/** A real modal: underlying chart controls and autosave are paused. */
class ChartDiscardSubState extends FlxSubState
{
    var message:String;
    var onResult:Bool->Void;
    var resolving:Bool = false;
    var keysReady:Bool = false;

    public function new(message:String, onResult:Bool->Void)
    {
        super(0x00000000);
        this.message = message;
        this.onResult = onResult;
    }

    override public function create():Void
    {
        super.create();
        var w = 500;
        var x = Std.int((FlxG.width - w) / 2);
        var y = Std.int((FlxG.height - 152) / 2);
        var shade = Theme.box(0, 0, FlxG.width, FlxG.height, 0xCD0B111B, 0);
        shade.scrollFactor.set(0, 0);
        add(shade);
        var panel = Theme.box(x, y, w, 152);
        panel.scrollFactor.set(0, 0);
        add(panel);
        var title = Theme.text(x + 16, y + 12, w - 32, "UNSAVED CHANGES", 20, Theme.EVENT);
        title.scrollFactor.set(0, 0);
        add(title);
        var detail = Theme.text(x + 16, y + 50, w - 32, message, 15);
        detail.scrollFactor.set(0, 0);
        add(detail);
        add(Theme.button(x + 16, y + 98, 228, 34, "Cancel", function() finish(false)));
        add(Theme.button(x + 256, y + 98, 228, 34, "Discard", function() finish(true), "danger"));
    }

    override public function update(elapsed:Float):Void
    {
        if (resolving) return;
        // Don't interpret the Escape that opened the dialog as its cancellation.
        if (!FlxG.keys.pressed.ESCAPE && !FlxG.keys.pressed.ENTER) keysReady = true;
        if (keysReady && (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.ENTER)) {
            finish(false);
            return;
        }
        super.update(elapsed);
    }

    function finish(discard:Bool):Void
    {
        if (resolving) return;
        resolving = true;
        var callback = onResult;
        onResult = null;
        if (callback != null) callback(discard);
        close();
    }
}
