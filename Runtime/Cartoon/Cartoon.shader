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
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareDepthTexture.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareNormalsTexture.hlsl"

            CBUFFER_START(UnityPerMaterial)
                float4 _Ink;
                float _Width, _Strength, _Bands, _BandStrength;
            CBUFFER_END

            float EyeDistance(float2 uv)
            {
                float depth = SampleSceneDepth(uv);
                return IsPerspectiveProjection() ? LinearEyeDepth(depth, _ZBufferParams) : LinearDepthToEyeDepth(depth);
            }

            float EdgeAt(float2 uv, float distance, float3 normal)
            {
                float gap = (EyeDistance(uv) - distance) / max(distance, 0.001);
                float bend = 1 - saturate(dot(normal, SampleSceneNormals(uv)));
                return max(smoothstep(0.012, 0.06, gap), 0.5 * smoothstep(0.2, 0.8, bend));
            }

            float Outline(float2 uv, float3 source)
            {
                float distance = EyeDistance(uv);
                if (distance >= _ProjectionParams.z * 0.995) return 0;
                float3 normal = SampleSceneNormals(uv);
                float2 stepUV = _BlitTexture_TexelSize.xy * _Width;
                float2 x = float2(stepUV.x, 0);
                float2 y = float2(0, stepUV.y);
                float horizontal = max(EdgeAt(uv + x, distance, normal), EdgeAt(uv - x, distance, normal));
                float vertical = max(EdgeAt(uv + y, distance, normal), EdgeAt(uv - y, distance, normal));
                return max(horizontal, vertical);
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
