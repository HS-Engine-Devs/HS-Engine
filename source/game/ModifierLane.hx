package game;

/** Resolved visual state for one lane. Travel is monotonic except the deliberate
    direction change through reverse=0.5. None of these values changes hit timing. */
class ModifierLane {
    public var index(default,null):Int;
    public var x:Float=0;
    public var y:Float=0;
    public var angle:Float=0;
    public var alpha:Float=1;
    public var scale:Float=1;
    public var reverse:Float=0;
    public var speed:Float=1;
    public var boost:Float=0;
    public var brake:Float=0;
    public var drunk:Float=0;
    public var tipsy:Float=0;
    public var tornado:Float=0;
    public var wave:Float=0;
    public var split:Float=0;
    public var alternate:Float=0;
    public var cross:Float=0;
    public var flip:Float=0;
    public var invert:Float=0;
    public var stealth:Float=0;
    public var hidden:Float=0;
    public var sudden:Float=0;
    public var blink:Float=0;
    public var mini:Float=0;
    public var perspective:Float=0;
    public var bumpy:Float=0;
    public var beatPulse:Float=0;
    public var spin:Float=0;
    public var confusion:Float=0;
    public var modifiedTravel(default,null):Bool=false;
    public var effectiveDown(default,null):Bool=false;
    var direction:Float=1;
    var phase:Float=0;
    var songBeat:Float=0;
    public function new(index:Int) { this.index=index; }
    public function reset():Void {
        x=0; y=0; angle=0; reverse=0; boost=0; brake=0; drunk=0; tipsy=0;
        tornado=0; wave=0; split=0; alternate=0; cross=0; flip=0; invert=0;
        stealth=0; hidden=0; sudden=0; blink=0; mini=0; perspective=0;
        bumpy=0; beatPulse=0; spin=0; confusion=0;
        alpha=1; scale=1; speed=1;
    }
    public function set(name:String,v:Float):Void {
        // Explicit typed assignments (no reflection in the render loop).
        switch (name) {
            case "x": x=v; case "y": y=v; case "angle": angle=v;
            case "alpha": alpha=v; case "scale": scale=v; case "speed": speed=v;
            case "reverse": reverse=v; case "boost": boost=v; case "brake": brake=v;
            case "drunk": drunk=v; case "tipsy": tipsy=v; case "tornado": tornado=v; case "wave": wave=v;
            case "split": split=v; case "alternate": alternate=v; case "cross": cross=v;
            case "flip": flip=v; case "invert": invert=v; case "stealth": stealth=v;
            case "hidden": hidden=v; case "sudden": sudden=v; case "blink": blink=v;
            case "mini": mini=v; case "perspective": perspective=v; case "bumpy": bumpy=v;
            case "beat": beatPulse=v; case "spin": spin=v; case "confusion": confusion=v;
            default:
        }
    }
    public function finish(beat:Float,down:Bool,height:Float,spacing:Float):Void {
        songBeat=beat;
        phase=beat*Math.PI+index*Math.PI/2;
        var sign=1-2*reverse;
        if (index>=2) sign*=1-2*split;
        if (index%2==1) sign*=1-2*alternate;
        if (index==1 || index==2) sign*=1-2*cross;
        var reversed=(1-sign)/2;
        direction=(down?-1:1)*sign;
        effectiveDown=direction<0;
        modifiedTravel=Math.abs(sign-1)>0.000001 || speed!=1 || boost!=0 || brake!=0;
        x+=(3-2*index)*spacing*flip+(index%2==0?1:-1)*spacing*invert;
        x+=Math.sin(phase)*32*drunk+Math.sin(beat*Math.PI*2)*18*beatPulse;
        y+=(down?-1:1)*Math.max(0,height-200)*reversed;
        y+=Math.cos(phase)*26*tipsy+Math.sin(beat*Math.PI*2+index*0.8)*28*bumpy;
        angle+=confusion*180;
        scale*=1-0.65*mini;
    }
    /** Signed distance from the strum, for a timestamp relative to now. */
    public inline function travel(remaining:Float, baseSpeed:Float):Float {
        var t=ModchartMath.unit(Math.abs(remaining)/900);
        // Continuous, monotonic speed curve; exactly zero at the judgement line.
        var warp=1+0.6*(boost-brake)*(1-t);
        return remaining*0.45*baseSpeed*speed*warp*direction;
    }
    /** Horizontal path. Use head time for a complete sustain chain. */
    public inline function pathX(remaining:Float):Float {
        var d=Math.max(0,remaining);
        var t=d/500;
        return 42*drunk*(Math.sin(phase+t)-Math.sin(phase))
            + 90*tornado*(Math.sin(t*2+index*0.7)-Math.sin(index*0.7))
            + 55*wave*Math.sin(t*2.5)
            - (index-1.5)*50*perspective*ModchartMath.unit(d/1000);
    }
    public inline function noteAlpha(remaining:Float):Float {
        return alpha*(1-stealth)*(1-hidden*(1-ModchartMath.fade(remaining,600,160,true)))
            *(1-sudden*(1-ModchartMath.fade(remaining,600,160,false)))
            *(1-blink*(0.5-0.5*Math.sin(songBeat*Math.PI*4)));
    }
    public inline function noteScale(remaining:Float):Float return scale*(1-0.55*perspective*ModchartMath.unit(Math.max(0,remaining)/1000));
    public inline function noteAngle(remaining:Float):Float return angle+360*spin*ModchartMath.unit(Math.max(0,remaining)/700);
}
