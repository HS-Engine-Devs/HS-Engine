package system;

using StringTools;

/** Keyboard binding rules shared by the controls screen and its tests. */
class KeyBindRules
{
    public static var directions(default, null):Array<String> = ["LEFT", "DOWN", "UP", "RIGHT"];
    public static var defaults(default, null):Array<String> = ["A", "S", "W", "D"];

    public static function clean(key:String):String
        return key == null ? "" : key.trim().toUpperCase();

    public static function problem(keys:Array<String>, lane:Int, key:String, isKnown:String->Bool, resetKey:String = "R"):String
    {
        key = clean(key);
        if (lane < 0 || lane >= directions.length || key == "" || key == "NONE" || key == "ANY" || !isKnown(key))
            return "Unknown key. Try another one.";

        // Match Controls.loadKeyBinds and KeyBinds.keyCheck. The latter rejects
        // numpad keys, so never display a binding that will be silently discarded.
        if (key.startsWith("NUMPAD"))
            return "Numpad keys are not supported by the current input system.";
        if (["ESCAPE", "ENTER", "BACKSPACE", "SPACE", "TAB", "F10", "P"].indexOf(key) >= 0
            || key == clean(resetKey))
            return key + " is reserved by the engine.";

        var arrowLane = directions.indexOf(key);
        if (arrowLane >= 0 && arrowLane != lane)
            return key + " is already the fixed arrow for " + directions[arrowLane] + ".";

        if (keys != null) {
            for (i in 0...keys.length)
                if (i != lane && clean(keys[i]) == key)
                    return key + " is already assigned to " + directions[i] + ".";
        }
        return "";
    }

    /** Keep every usable existing binding first; fill only missing/conflicting slots. */
    public static function normalize(raw:Array<String>, isKnown:String->Bool, resetKey:String = "R"):Array<String>
    {
        var result:Array<String> = ["", "", "", ""];
        for (i in 0...directions.length) {
            var key = raw != null && i < raw.length ? clean(raw[i]) : "";
            if (problem(result, i, key, isKnown, resetKey) == "") result[i] = key;
        }

        for (i in 0...directions.length) {
            if (result[i] != "") continue;
            var candidates = [defaults[i], directions[i], "D", "F", "J", "K", "A", "S", "W", "I", "L"];
            for (candidate in candidates) {
                if (problem(result, i, candidate, isKnown, resetKey) == "") {
                    result[i] = candidate;
                    break;
                }
            }
        }
        return result;
    }

    public static function display(key:String):String
    {
        return switch (clean(key)) {
            case "ZERO": "0";
            case "ONE": "1";
            case "TWO": "2";
            case "THREE": "3";
            case "FOUR": "4";
            case "FIVE": "5";
            case "SIX": "6";
            case "SEVEN": "7";
            case "EIGHT": "8";
            case "NINE": "9";
            case "LBRACKET": "L BRACKET";
            case "RBRACKET": "R BRACKET";
            case "": "-";
            default: clean(key);
        };
    }
}
