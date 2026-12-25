package system;

/** Interpret author-supplied durations in seconds, milliseconds or beats. */
class EventDuration {
    public static function seconds(value:String, beatMs:Float):Float {
        if (value == null || StringTools.trim(value) == "") return 0;
        var text = StringTools.trim(value).toLowerCase();
        var factor:Float = 1;
        if (StringTools.endsWith(text, "ms")) {
            factor = 0.001;
            text = text.substr(0, text.length - 2);
        } else if (StringTools.endsWith(text, "b")) {
            factor = beatMs / 1000;
            text = text.substr(0, text.length - 1);
        } else if (StringTools.endsWith(text, "s")) {
            text = text.substr(0, text.length - 1);
        }
        text = StringTools.trim(text);
        var numeric = ~/^[+]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)$/;
        if (!numeric.match(text)) return Math.NaN;
        var result = Std.parseFloat(text) * factor;
        return Math.isFinite(result) && result >= 0 ? result : Math.NaN;
    }
}
