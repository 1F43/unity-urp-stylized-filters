// Shares sampling functions across camera filters.

#ifndef STYLIZED_CAMERA_FILTER
#define STYLIZED_CAMERA_FILTER

#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
#include "Packages/com.unity.render-pipelines.core/Runtime/Utilities/Blit.hlsl"

float _FilterWeight;

float4 FilterSource(float2 uv)
{
    return SAMPLE_TEXTURE2D_X_LOD(_BlitTexture, sampler_LinearClamp, uv, 0);
}

float3 ApplyFilter(float2 uv, float3 source);

float4 FilterFragment(Varyings input) : SV_Target
{
    UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);
    float4 source = FilterSource(input.texcoord);
    float3 filtered = ApplyFilter(input.texcoord, source.rgb);
    return float4(lerp(source.rgb, filtered, _FilterWeight), source.a);
}

#endif
