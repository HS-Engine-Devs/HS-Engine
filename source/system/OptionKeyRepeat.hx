package system;

/** Real-time key repeat: taps are immediate and holds accelerate independently of FPS. */
class OptionKeyRepeat {
    public var first(default, null):Bool = false;
    var direction:Int = 0;
    var heldTime:Float = 0;
    var nextAt:Float = 0;

    public function new() {}

    public function reset():Void {
        direction = 0;
        first = false;
        heldTime = 0;
        nextAt = 0;
    }

    public function tick(requestedDirection:Int, pressed:Bool, elapsed:Float, numeric:Bool):Int {
        first = false;
        if (requestedDirection == 0) {
            reset();
            return 0;
        }
        if (pressed || direction != requestedDirection) {
            direction = requestedDirection;
            heldTime = 0;
            nextAt = 0.23;
            first = true;
            return 1;
        }
        heldTime += Math.max(0, Math.min(elapsed, 0.25));
        var count = 0;
        while (heldTime + 0.00000001 >= nextAt && count < 16) {
            var interval = !numeric ? 0.18 : nextAt < 0.65 ? 0.055 : nextAt < 1.25 ? 0.03 : 0.016;
            nextAt += interval;
            count++;
        }
        return count;
    }
}
