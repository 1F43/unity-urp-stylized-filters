// Combines strokes and ink into the sketch filter.

#include "../Shaders/SceneEdges.hlsl"

#include "../Surfaces/SurfaceMask.hlsl"

float StrokePressure(float2 uv, float light, float contrast)
{
    // Anchor tapered sections to the surface as the camera pans.
    float depth = SampleSceneDepth(uv);
    #if !UNITY_REVERSED_Z
        depth = lerp(UNITY_NEAR_CLIP_VALUE, 1, depth);
    #endif
    float3 world = ComputeWorldSpacePosition(uv, depth, UNITY_MATRIX_I_VP);
    float bend = sin(dot(world, float3(2.3, -3.2, 1.7)));
    float sweep = sin(dot(world, float3(4.1, 5.7, -3.5)) + 1.6 * bend);
    float accent = sin(dot(world, float3(-8.3, 9.7, 6.4)) - bend);
    float shade = 1 - smoothstep(0.19, 0.69, light);
    return saturate(0.17 + 0.37 * shade + 0.16 * contrast + 0.32 * sweep + 0.15 * accent);
}

float2 CornerGradient(float4 corners)
{
    return float2(corners.y + corners.w - corners.x - corners.z,
                  corners.z + corners.w - corners.x - corners.y);
}

#include "Bark.hlsl"
#include "Water.hlsl"
#include "Grass.hlsl"
#include "FoliageSketch.hlsl"

float4 SketchFragment(Varyings input) : SV_Target
{
    UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);
    float2 uv = input.texcoord;
    float4 surface = SurfaceMask(uv);
    [branch] if (surface.z == 0 && surface.y > 0)
    {
        float4 grass = GrassSketch(uv, surface);
        grass.b *= _SurfaceStrengths.x;
        return grass;
    }

    float3 source = FilterSource(uv).rgb;
    SceneEdges edges = MeasureEdges(uv, source, 1);
    float fade = 1 - smoothstep(0.55 * _Range, _Range, edges.distance);
    float silhouette = smoothstep(_DepthThreshold, _DepthThreshold * 3, edges.silhouette) * edges.coherence;
    float crease = smoothstep(0.055, 0.26, edges.crease) * edges.continuity * _CreaseStrength;
    float depthWeight = smoothstep(0.025, 0.55, edges.silhouette);
    float strength = max(silhouette, crease);
    float width = silhouette > crease ? lerp(0.42, 1, depthWeight) * edges.coherence : 0.15 * crease;
    float material = 0;
    float distance = edges.distance;
    float2 r = _BlitTexture_TexelSize.xy * 1.5;
    float4 a = SurfaceMask(uv - r);
    float4 b = SurfaceMask(uv + float2(r.x, -r.y));
    float4 c = SurfaceMask(uv + float2(-r.x, r.y));
    float4 d = SurfaceMask(uv + r);
    float2 nearby = saturate(surface.rg * (1 - surface.b) + a.rg * (1 - a.b) + b.rg * (1 - b.b)
        + c.rg * (1 - c.b) + d.rg * (1 - d.b));

    if (surface.z > 0.5)
    {
        WaterStrokes(surface, a, b, c, d, edges, strength, width);
        material = 0.75;
        distance = 40 * surface.w / max(0.001, 1 - surface.w);
    }
    else if (surface.z == 0 && surface.x > 0)
    {
        float4 leaf = float4(LeafCoverage(a), LeafCoverage(b), LeafCoverage(c), LeafCoverage(d));
        float pressure = StrokePressure(uv, sqrt(max(0, Luminance(source))), saturate(edges.contrast));
        float4 foliage = CrownSketch(uv, surface, leaf, float4(a.a, b.a, c.a, d.a), edges, pressure, fade);
        foliage.r *= _SurfaceStrengths.y;
        return foliage;
    }
    else if (surface.w > 0.5)
    {
        float support = BarkCoverage(a) + BarkCoverage(b) + BarkCoverage(c) + BarkCoverage(d);
        float trunk = smoothstep(0.4, 1.96, support);
        // Branches can meet at the same depth. Keep a fine crease where their normals turn.
        float joint = smoothstep(0.012, 0.16, edges.crease) * trunk * _CreaseStrength;
        float rim = silhouette * lerp(0.50, 1, trunk);
        float rimWidth = lerp(0.24, 1, depthWeight) * edges.coherence * lerp(0.13, 1, trunk);
        strength = max(rim, joint);
        width = joint > rim ? 0.55 * joint : rimWidth;
        material = 0.5;
    }
    else if (edges.sky > 0)
    {
        strength = edges.stroke * _DetailStrength * (1 - max(nearby.x, nearby.y));
        width = 0.08;
        fade = 1;
    }
    else
    {
        // A ledge can turn sharply without a large jump in depth.
        float turn = smoothstep(0.005, 0.055, edges.crease);
        float creaseInk = turn * (0.61 + 0.39 * edges.continuity) * _CreaseStrength;
        float relief = smoothstep(0.001, 0.014, edges.crease);
        float interior = edges.stroke * edges.alignment * relief * _DetailStrength;
        float contour = max(creaseInk, interior);
        strength = max(strength, contour);
        width = max(width, 0.43 * contour);
        strength *= 1 - max(nearby.x, nearby.y) * (1 - silhouette);
    }

    if (surface.z < 0.5 && edges.sky == 0)
    {
        bool wood = material == 0.5;
        float contrast = smoothstep(0.04, 0.64, edges.contrast);
        float pressure = StrokePressure(uv, sqrt(max(0, Luminance(source))), contrast);
        float contour = smoothstep(0.2, 0.9, silhouette);
        pressure = lerp(pressure, max(pressure, 0.68), contour);
        strength *= smoothstep(0.12, 0.48, pressure);
        width *= smoothstep(0.12, 0.80, pressure);

        [branch] if (wood && edges.contrast > 0.035 && edges.alignment > 0.16)
        {
            float mark = BarkStroke(uv, edges);
            mark *= edges.continuity * smoothstep(0.12, 0.52, pressure) * saturate(_DetailStrength * 2);
            if (mark > strength)
            {
                strength = mark;
                width = 0.34 * pressure;
            }
        }
    }
    if (surface.z > 0.5)
        fade = 1 - smoothstep(0.55 * _Range, _Range, distance);
    if (material == 0.5) strength *= _SurfaceStrengths.z;
    if (material == 0.75) strength *= _SurfaceStrengths.w;
    float perspective = rsqrt(1 + max(0, distance - 12) * 0.016);
    float moon = smoothstep(0.04, 0.18, -edges.detail) * strength * fade;
    return float4(strength * fade, width * perspective, moon, material);
}
