// Forms pigment patches on the quiet side of an edge, preserving fine marks across it.

#ifndef STYLIZED_WATERCOLOR
#define STYLIZED_WATERCOLOR

TEXTURE2D_X(_StylizedWash);

float3 WetPaint(float2 uv)
{
    return SAMPLE_TEXTURE2D_X_LOD(_StylizedWash, sampler_LinearClamp, uv, 0).rgb;
}

float PigmentWeight(float3 delta, float tolerance)
{
    float match = saturate(1 - dot(delta, delta) / (tolerance * tolerance));
    return match * match;
}

float4 WashFragment(Varyings input) : SV_Target
{
    UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);
    float2 uv = input.texcoord;
    float3 center = sqrt(max(0, FilterSource(uv).rgb));
    float tolerance = lerp(0.105, 0.20, _Watercolor) * lerp(0.55, 1, smoothstep(0, 0.34, Luminance(center)));
    float3 sum = center * 2;
    float total = 2;
    [unroll] for (int y = -1; y <= 1; y++)
    {
        [unroll] for (int x = -1; x <= 1; x++)
        {
            if (x == 0 && y == 0) continue;
            float3 tap = sqrt(max(0, FilterSource(uv + float2(x, y) * _BlitTexture_TexelSize.xy).rgb));
            float w = PigmentWeight(tap - center, tolerance);
            sum += tap * w;
            total += w;
        }
    }
    return float4(sum / total, 1);
}

// Soft quadrant selection avoids a hard change of brush direction as the camera moves.
float4 PaintPatch(float3 center, float3 x, float3 y, float3 corner, float tolerance)
{
    float3 mean = (center + x + y + corner) * 0.25;
    float3 spread = abs(x - y) + abs(center - corner);
    float variation = dot(spread, spread) / (tolerance * tolerance);
    float weight = PigmentWeight(mean - center, tolerance) / (1 + variation * variation);
    return float4(mean * weight, weight);
}

float3 WatercolorWash(float2 uv, float3 source, float night)
{
    float2 r = _BlitTexture_TexelSize.xy * lerp(2.5, 5, _Watercolor);
    float3 center = WetPaint(uv);
    float3 left = WetPaint(uv - float2(r.x, 0));
    float3 right = WetPaint(uv + float2(r.x, 0));
    float3 up = WetPaint(uv + float2(0, r.y));
    float3 down = WetPaint(uv - float2(0, r.y));
    float tolerance = lerp(0.18, 0.32, _Watercolor) * lerp(0.55, 1, smoothstep(0, 0.34, Luminance(center)));

    float4 patches = PaintPatch(center, left, down, WetPaint(uv - r), tolerance);
    patches += PaintPatch(center, right, down, WetPaint(uv + float2(r.x, -r.y)), tolerance);
    patches += PaintPatch(center, left, up, WetPaint(uv + float2(-r.x, r.y)), tolerance);
    patches += PaintPatch(center, right, up, WetPaint(uv + r), tolerance);

    // A thin branch or blade may have no matching quadrant. Keep the original stroke there.
    float support = smoothstep(0.025, 0.65, patches.w);
    float3 wash = lerp(source, patches.rgb / max(0.0001, patches.w), support);
    float3 accent = source - center;
    wash += accent * support * 0.55;

    float value = Luminance(wash);
    float surround = Luminance((left + right + up + down) * 0.25 - center);
    float pool = smoothstep(0.018, 0.105, surround) * support;
    float shadow = 1 - smoothstep(0.2, 0.55, value);
    float3 pigment = wash + (wash - value) * lerp(0.10, -0.18, shadow);
    pigment += float3(0.013, 0.006, -0.025) * (1 - shadow) * (1 - night) * support;
    return max(0, pigment * (1 - 0.12 * pool));
}

#endif
