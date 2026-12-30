package shaders;

import flixel.system.FlxAssets.FlxShader;

/** Editor-only, non-destructive matte treatment for notes behind the playhead.
    One fixed strength per shared instance keeps the uniforms batch-safe. */
class ChartPassedNoteShader extends FlxShader
{
    @:glFragmentSource('
        #pragma header
        uniform float uPassed;

        void main()
        {
            vec4 source = flixel_texture2D(bitmap, openfl_TextureCoordv);
            if (source.a <= 0.0) {
                gl_FragColor = source;
                return;
            }

            // Preserve the texture alpha and original edge coverage.
            vec3 original = clamp(source.rgb / source.a, 0.0, 1.0);
            float luma = dot(original, vec3(0.299, 0.587, 0.114));
            float value = max(original.r, max(original.g, original.b));

            // Subdued, but still recognizable lane colors. Protect the dark
            // outlines so that the shape remains readable on the checkerboard.
            vec3 matte = mix(original, vec3(luma), 0.32) * 0.72;
            float inkProtection = smoothstep(0.08, 0.36, value);
            vec3 result = mix(original, matte, uPassed * inkProtection);

            gl_FragColor = vec4(result * source.a, source.a);
        }
    ')

    public function new(amount:Float)
    {
        super();
        uPassed.value = [Math.max(0, Math.min(1, amount))];
    }
}
