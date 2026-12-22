package shaders;

import flixel.system.FlxAssets.FlxShader;

class SelectionShader extends FlxShader
{
    @:glFragmentSource('
        #pragma header

        void main()
        {
            vec4 source = flixel_texture2D(
                bitmap, openfl_TextureCoordv
            );

            if (source.a <= 0.0) {
                gl_FragColor = source;
                return;
            }

            vec3 original = clamp(
                source.rgb / source.a, 0.0, 1.0
            );

            float value = max(
                original.r, max(original.g, original.b)
            );

            float luminance = dot(
                original, vec3(0.299, 0.587, 0.114)
            );

            float tone = value * 0.65 + luminance * 0.35;

            vec3 shadow = vec3(0.035, 0.105, 0.235);
            vec3 blue   = vec3(0.105, 0.405, 0.91);
            vec3 ice    = vec3(0.36, 0.82, 1.0);
            vec3 shine  = vec3(0.88, 0.98, 1.0);

            vec3 selected = mix(
                shadow, blue,
                smoothstep(0.10, 0.48, tone)
            );

            selected = mix(
                selected, ice,
                smoothstep(0.38, 0.94, tone)
            );

            float neutral = min(
                original.r, min(original.g, original.b)
            );

            selected = mix(
                selected, shine,
                smoothstep(0.62, 0.98, neutral)
            );

            gl_FragColor = vec4(
                selected * source.a, source.a
            );
        }
    ')

    public function new()
    {
        super();
    }
}
