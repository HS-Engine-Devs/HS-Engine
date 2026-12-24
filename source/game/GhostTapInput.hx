package game;

/** Separate pressed lanes from the notes currently eligible to be hit. */
class GhostTapInput {
    public static function unmatched(pressed:Array<Bool>, accepted:Array<Int>, ghostTapping:Bool):Array<Int> {
        var result:Array<Int> = [];
        if (ghostTapping) return result;
        for (lane in 0...4) {
            if (lane < pressed.length && pressed[lane] && !accepted.contains(lane))
                result.push(lane);
        }
        return result;
    }

    public static function missAnimation(lane:Int):String {
        return switch (lane) {
            case 0: "singLEFTmiss";
            case 1: "singDOWNmiss";
            case 2: "singUPmiss";
            case 3: "singRIGHTmiss";
            default: null;
        };
    }
}
