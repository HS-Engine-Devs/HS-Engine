package game;

import flixel.FlxSprite;

/** The editor can borrow an atlas renderer for an onion-skin pose. It owns
    neither the renderer nor its textures; Character remains their owner. */
class CharacterAtlasGhost extends FlxSprite {
    public var atlasRenderer:CharacterAdobeAtlas;

    override public function draw():Void {
        if (atlasRenderer == null) { super.draw(); return; }
        var a = animation.curAnim;
        if (a != null && a.frames.length > 0) atlasRenderer.renderPose(this, a.frames[a.curFrame]);
    }
}
