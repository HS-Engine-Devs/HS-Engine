package shaders;

import flixel.system.FlxAssets.FlxShader;

/** Per-atlas RGB/alpha multiplier for directly batched Adobe poses. */
class AdobeTintShader extends FlxShader {
    @:glFragmentSource('
        #pragma header
        uniform vec4 uAtlasTint;
        void main() {
            vec4 source = flixel_texture2D(bitmap, openfl_TextureCoordv);
            gl_FragColor = vec4(source.rgb * uAtlasTint.rgb * uAtlasTint.a, source.a * uAtlasTint.a);
        }
    ')
    public function new() {
        super();
        setTint(1,1,1,1);
    }

    public function setTint(r:Float,g:Float,b:Float,a:Float):Void {
        uAtlasTint.value = [r,g,b,a];
    }
}
