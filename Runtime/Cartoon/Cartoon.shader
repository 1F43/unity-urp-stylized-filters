// Combines ink contours with broad bands of light while keeping the scene colors.

Shader "Unity URP Stylized Filters/Cartoon"
{
    Properties
    {
        _Ink ("Outline color", Color) = (0.061, 0.048, 0.115, 1)
        _Width ("Outline width", Range(0.5, 3)) = 1
        _Strength ("Outline strength", Range(0, 1)) = 0.65
        [IntRange] _Bands ("Shading levels", Range(3, 12)) = 5
        _BandStrength ("Shading strength", Range(0, 1)) = 0.75
        _FilterWeight ("Amount", Range(0, 1)) = 1
    }
    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" }
        Pass
        {
            Name "Cartoon"
            ZWrite Off ZTest Always Cull Off
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment FilterFragment
            #pragma target 3.5
            #include "../Shaders/Filter.hlsl"

            CBUFFER_START(UnityPerMaterial)
                float4 _Ink;
                float _Width, _Strength, _Bands, _BandStrength;
            CBUFFER_END

            float Tone(float2 uv)
            {
                return sqrt(max(0, Luminance(FilterSource(uv).rgb)));
            }

            float Outline(float2 uv, float3 source)
            {
                float2 stepUV = _BlitTexture_TexelSize.xy * _Width;
                float2 x = float2(stepUV.x, 0);
                float2 y = float2(0, stepUV.y);
                float2 slope = float2(Tone(uv + x) - Tone(uv - x), Tone(uv + y) - Tone(uv - y));
                return smoothstep(0.10, 0.34, length(slope));
            }

            float3 ApplyFilter(float2 uv, float3 source)
            {
                float3 pigment = sqrt(max(0, source));
                float level = Luminance(pigment) * _Bands;
                float band = floor(level) + smoothstep(0.28, 0.72, frac(level));
                float3 paint = max(0, pigment + (band - level) * _BandStrength / _Bands);
                float coverage = _Strength * Outline(uv, source);
                return lerp(paint * paint, _Ink.rgb, coverage);
            }
            ENDHLSL
        }
    }
}
