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
            #pragma multi_compile_fragment _ _GBUFFER_NORMALS_OCT
            #include "../Shaders/SceneEdges.hlsl"

            CBUFFER_START(UnityPerMaterial)
                float4 _Ink;
                float _Width, _Strength, _Bands, _BandStrength;
            CBUFFER_END

            float Outline(float2 uv, float3 source)
            {
                SceneEdges edges = MeasureEdges(uv, source, _Width);
                if (edges.sky > 0) return 0;
                float silhouette = smoothstep(0.009, 0.05, edges.silhouette) * edges.coherence;
                float crease = smoothstep(0.005, 0.055, edges.crease) * edges.continuity;
                return max(silhouette, max(0.55 * crease, 0.32 * edges.stroke));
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
