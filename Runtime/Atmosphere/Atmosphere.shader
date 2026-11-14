// Applies atmospheric effects to the camera image.

Shader "Unity URP Stylized Filters/Atmosphere"
{
    Properties
    {
        _Atmosphere ("Atmospheric perspective", Range(0, 1)) = 0.3
    }
    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" }
        Pass
        {
            ZWrite Off ZTest Always Cull Off
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment FilterFragment
            #pragma target 3.5
            #include "../Shaders/Filter.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareDepthTexture.hlsl"

            float _Atmosphere;

            float3 ApplyFilter(float2 uv, float3 source)
            {
                float depth = SampleSceneDepth(uv);
                float distance = IsPerspectiveProjection() ? LinearEyeDepth(depth, _ZBufferParams) : LinearDepthToEyeDepth(depth);
                float sky = step(_ProjectionParams.z * 0.995, distance);
                float travel = max(0, distance - 14);
                float haze = (1 - exp2(-travel / 135)) * _Atmosphere * (1 - sky);
                float3 horizon = max(0, unity_FogColor.rgb) * float3(0.83, 0.94, 1.06);
                return lerp(source, horizon, haze * 0.72);
            }
            ENDHLSL
        }
    }
}
