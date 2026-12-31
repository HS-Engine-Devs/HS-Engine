package system;

/**
 * BPM as a function of normalized musical progress u (quarter-note beats).
 * Time is proportional to the integral of 1/BPM, not BPM.
 * Linear and exponential custom curves use analytic integrals; smooth uses
 * cached composite 8-point Gauss-Legendre quadrature.
 */
class BeatTempoCurve {
    static inline var BINS:Int = 128;
    static var NODES:Array<Float> = [0.1834346424956498,0.5255324099163290,0.7966664774136267,0.9602898564975363];
    static var WEIGHTS:Array<Float> = [0.3626837833783620,0.3137066458778873,0.2223810344533745,0.1012285362903763];

    var start:Float;
    var end:Float;
    var delta:Float;
    var mode:String;
    var k:Float;
    var expK:Float;
    var prefix:Array<Float>;
    public var total(default,null):Float;

    public function new(start:Float,end:Float,mode:String,tension:Float) {
        this.start = start;
        this.end = end;
        this.delta = end-start;
        this.mode = mode;
        this.k = mode == "curve" ? 10*Math.max(-1,Math.min(1,tension)) : 0;
        this.expK = expMinusOne(k);

        if (mode == "smooth" && delta != 0) {
            prefix = [0.0];
            for (i in 0...BINS)
                prefix.push(prefix[i]+gauss(i/BINS,(i+1)/BINS));
        }
        total = integral(1);
    }

    /** exp(x)-1 without loss of precision near zero, on every Haxe target. */
    static function expMinusOne(x:Float):Float {
        if (Math.abs(x) < 0.0001)
            return x*(1+x*(0.5+x*(1/6+x*(1/24+x/120))));
        return Math.exp(x)-1;
    }

    /** ln(1+x)/x, including the removable singularity at zero. */
    static function logRatio(x:Float):Float {
        if (Math.abs(x) < 0.0001)
            return 1+x*(-0.5+x*(1/3+x*(-0.25+x*0.2)));
        return Math.log(1+x)/x;
    }

    function shape(u:Float):Float {
        return switch (mode) {
            case "hold": 0.0;
            case "smooth": u*u*(3-2*u);
            case "curve": k == 0 ? u : expMinusOne(k*u)/expK;
            default: u;
        }
    }

    public function bpmAtBeatFraction(u:Float):Float {
        var f = shape(Math.max(0,Math.min(1,u)));
        return start*(1-f)+end*f;
    }

    function gauss(a:Float,b:Float):Float {
        var mid = (a+b)*0.5;
        var half = (b-a)*0.5;
        var sum = 0.0;
        for (i in 0...NODES.length) {
            var d = half*NODES[i];
            sum += WEIGHTS[i]*(1/bpmAtBeatFraction(mid-d)+1/bpmAtBeatFraction(mid+d));
        }
        return sum*half;
    }

    /** Integral from 0 to u of 1/BPM(u). Multiplying by N*60000 gives ms. */
    public function integral(u:Float):Float {
        u = Math.max(0,Math.min(1,u));
        if (u == 0 || mode == "hold" || delta == 0) return u/start;
        if (prefix != null) {
            var i = Std.int(Math.min(BINS-1,Math.floor(u*BINS)));
            return prefix[i]+gauss(i/BINS,u);
        }
        if (k == 0)
            return u/start*logRatio(delta*u/start);

        // Algebraically equivalent to:
        // (expm1(k) / (k*(start*exp(k)-end))) * (k*u - ln(B(u)/start))
        // Factor out the removable singularity start*exp(k)==end.
        var e = expMinusOne(k*u);
        var f = e/expK;
        var bpm = start*(1-f)+end*f;
        var z = (start*e-delta*f)/bpm;
        // The direct log quotient is accurate even when z approaches -1.
        var ratio = Math.abs(z) < 0.0001 ? logRatio(z) : (k*u-Math.log(bpm/start))/z;
        return (e/k)/bpm*ratio;
    }

    public function timeFraction(u:Float):Float {
        if (u <= 0) return 0;
        if (u >= 1) return 1;
        return integral(u)/total;
    }

    /** Invert normalized elapsed time to beat progress. */
    public function beatFraction(v:Float):Float {
        if (v <= 0) return 0;
        if (v >= 1) return 1;
        if (mode == "hold" || delta == 0) return v;
        var target = v*total;
        if (mode != "smooth" && k == 0) {
            var x = delta*target;
            var u = start*target*(x == 0 ? 1 : expMinusOne(x)/x);
            return Math.max(0,Math.min(1,u));
        }

        // Safeguarded Newton. d/du integral = 1/BPM(u) > 0.
        var lo = 0.0;
        var hi = 1.0;
        if (prefix != null) {
            var l = 0;
            var r = BINS;
            while (l+1 < r) {
                var m = (l+r) >> 1;
                if (prefix[m] <= target) l = m; else r = m;
            }
            lo = l/BINS;
            hi = r/BINS;
        }
        var u = Math.max(lo,Math.min(hi,v));
        for (i in 0...56) {
            var error = integral(u)-target;
            if (Math.abs(error) <= 2e-14*total) break;
            if (error > 0) hi = u; else lo = u;
            if (hi-lo <= 1e-14) { u = (lo+hi)*0.5; break; }
            var next = u-error*bpmAtBeatFraction(u);
            if (!Math.isFinite(next) || next <= lo || next >= hi) next = (lo+hi)*0.5;
            if (next == u) break;
            u = next;
        }
        return Math.max(0,Math.min(1,u));
    }

    public function bpmAtTimeFraction(v:Float):Float {
        return bpmAtBeatFraction(beatFraction(v));
    }

    /** BPM always counts quarter notes, independent of the current meter. */
    public static function beatsInBars(bars:Float,numerator:Int,denominator:Int):Float {
        if (!Math.isFinite(bars) || bars < 0 || numerator <= 0 || denominator <= 0)
            return Math.NaN;
        return bars*numerator*4.0/denominator;
    }
}
