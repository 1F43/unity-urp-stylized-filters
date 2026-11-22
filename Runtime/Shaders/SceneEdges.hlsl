// Detects scene contours for screen effects.

#ifndef STYLIZED_SCENE_EDGES
#define STYLIZED_SCENE_EDGES

#include "Filter.hlsl"
#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareDepthTexture.hlsl"
#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareNormalsTexture.hlsl"

struct SceneEdges
{
    float distance;
    float silhouette;
    float overlap;
    float crease;
    float detail;
    float coherence;
    float continuity;
    float contrast;
    float alignment;
    float2 lightDirection;
    float stroke;
    float sky;
    float3 neighborhood;
};

float EyeDistance(float2 uv)
{
    float depth = SampleSceneDepth(uv);
    return IsPerspectiveProjection() ? LinearEyeDepth(depth, _ZBufferParams) : LinearDepthToEyeDepth(depth);
}

SceneEdges MeasureEdges(float2 uv, float3 color, float width)
{
    float2 stepUV = _BlitTexture_TexelSize.xy * width;
    float2 x = float2(stepUV.x, 0);
    float2 y = float2(0, stepUV.y);
    SceneEdges edges = (SceneEdges)0;
    edges.distance = EyeDistance(uv);
    edges.sky = step(_ProjectionParams.z * 0.995, edges.distance);

    // Opposing depth changes cancel on a continuous slope.
    float4 neighbors = float4(EyeDistance(uv - x), EyeDistance(uv + x),
                              EyeDistance(uv - y), EyeDistance(uv + y));
    float4 corners = float4(EyeDistance(uv - x - y), EyeDistance(uv + x - y),
                            EyeDistance(uv - x + y), EyeDistance(uv + x + y));
    float4 delta = (neighbors - edges.distance) / max(neighbors, edges.distance);
    float4 diagonal = (corners - edges.distance) / max(corners, edges.distance);
    float2 curvature = delta.xz + delta.yw;
    edges.silhouette = abs(curvature.x) > abs(curvature.y) ? curvature.x : curvature.y;
    edges.continuity = 1 - smoothstep(0.002, 0.012, abs(edges.silhouette));

    // A continuous contour has a consistent direction across the 3x3 footprint.
    float4 sides = clamp(delta * 80, -1, 1);
    float4 tips = clamp(diagonal * 80, -1, 1);
    float2 gradient = 2 * (sides.yw - sides.xz)
                    + float2(tips.y + tips.w - tips.x - tips.z, tips.z + tips.w - tips.x - tips.y);
    float change = max(max(abs(sides.x), abs(sides.y)), max(abs(sides.z), abs(sides.w)));
    edges.coherence = lerp(1, smoothstep(0.7, 3.8, length(gradient)), change);

    // Several pixels on the far side must belong to a more distant surface.
    float separation = max(1.2, edges.distance * 0.045);
    float4 farSides = smoothstep(separation, separation * 2, neighbors - edges.distance);
    float4 farTips = smoothstep(separation, separation * 2, corners - edges.distance);
    float2 gap = 2 * (farSides.yw - farSides.xz)
               + float2(farTips.y + farTips.w - farTips.x - farTips.z, farTips.z + farTips.w - farTips.x - farTips.y);
    edges.overlap = smoothstep(2.2, 4, length(gap));

    float3 nx = SampleSceneNormals(uv - x) - SampleSceneNormals(uv + x);
    float3 ny = SampleSceneNormals(uv - y) - SampleSceneNormals(uv + y);
    edges.crease = max(dot(nx, nx), dot(ny, ny)) * 0.25;

    float3 left = FilterSource(uv - x).rgb;
    float3 right = FilterSource(uv + x).rgb;
    float3 above = FilterSource(uv - y).rgb;
    float3 below = FilterSource(uv + y).rgb;
    edges.neighborhood = (left + right + above + below) * 0.25;

    // Check whether the same color boundary persists beyond the immediate pixels.
    float2 r = _BlitTexture_TexelSize.xy * (width + 0.5);
    float3 a = FilterSource(uv - r).rgb;
    float3 b = FilterSource(uv + float2(r.x, -r.y)).rgb;
    float3 c = FilterSource(uv + float2(-r.x, r.y)).rgb;
    float3 d = FilterSource(uv + r).rgb;
    float3 outerX = (b + d - a - c) * 0.5;
    float3 outerY = (c + d - a - b) * 0.5;
    float2 slope = float2(Luminance(outerX), Luminance(outerY));
    edges.lightDirection = slope * rsqrt(max(1e-10, dot(slope, slope)));
    float3 innerX = right - left;
    float3 innerY = below - above;
    float agreement = dot(innerX, outerX) + dot(innerY, outerY);
    float power = dot(innerX, innerX) + dot(innerY, innerY) + dot(outerX, outerX) + dot(outerY, outerY);
    edges.alignment = saturate(2 * agreement / (power + 1e-8));
    edges.neighborhood = lerp(edges.neighborhood, (a + b + c + d) * 0.25, 0.5);
    float local = max(0, Luminance(edges.neighborhood));
    float scale = rcp(local + 0.009);
    edges.contrast = sqrt(max(0, agreement) / 3) * scale;
    edges.detail = (local - Luminance(color)) * scale;

    // Trace the middle of a cloud transition. Isolated stars have no sustained gradient.
    [branch] if (edges.sky > 0)
    {
        float2 offset = stepUV * 7 * edges.lightDirection;
        float low = Luminance(FilterSource(uv - offset).rgb);
        float high = Luminance(FilterSource(uv + offset).rgb);
        float span = max(0, high - low);
        float position = (local - low) / max(span, 1e-5);
        float trace = 1 - smoothstep(0.04, 0.19, abs(position - 0.43));
        edges.stroke = trace * smoothstep(0.08, 0.32, span * scale)
                     * smoothstep(0.004, 0.03, edges.contrast) * smoothstep(0.17, 0.60, edges.alignment);
    }
    else
    {
        // Follow the darker side of broad paint changes, including shapes without depth or normals.
        float2 reach = stepUV * 2.6;
        float3 west = FilterSource(uv - float2(reach.x, 0)).rgb;
        float3 east = FilterSource(uv + float2(reach.x, 0)).rgb;
        float3 north = FilterSource(uv - float2(0, reach.y)).rgb;
        float3 south = FilterSource(uv + float2(0, reach.y)).rgb;
        float persistence = dot(outerX, east - west) + dot(outerY, south - north);
        float3 surround = (west + east + north + south) * 0.25;
        float edge = sqrt(max(0, persistence) / 3) * scale;
        float inset = (Luminance(surround) - local) * scale;
        edges.stroke = smoothstep(0.045, 0.22, edge) * smoothstep(0.008, 0.065, inset + 0.45 * edges.detail);
    }
    return edges;
}

#endif
