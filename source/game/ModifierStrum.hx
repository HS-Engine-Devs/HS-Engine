package game;

import flixel.FlxSprite;

/** Render the lane transform without moving the base sprite. HScript/Python
    setters and existing FlxTweens continue to address the unmodified position. */
class ModifierStrum extends FlxSprite {
    public var modifier:ModifierLane;
    public var customSkin:Bool=false;
    public function new(x:Float,y:Float) { super(x,y); }

    override public function draw():Void {
        var f=modifier;
        if (f==null || (f.x==0 && f.y==0 && f.angle==0 && f.alpha==1 && f.scale==1)) {
            super.draw(); return;
        }
        var bx=x; var by=y; var ba=angle; var opacity=alpha;
        var sx=scale.x; var sy=scale.y; var ox=offset.x; var oy=offset.y;
        x+=f.x; y+=f.y; angle+=f.angle; alpha*=f.alpha;
        scale.set(sx*f.scale,sy*f.scale);
        if (customSkin && frame!=null) {
            offset.x+=(frame.offset.x+frame.frame.width/2)*(scale.x-sx);
            offset.y+=(frame.offset.y+frame.frame.height/2)*(scale.y-sy);
        }
        super.draw();
        x=bx; y=by; angle=ba; alpha=opacity; scale.set(sx,sy); offset.set(ox,oy);
    }
}
