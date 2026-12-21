// Adds sketch strokes to vegetation.

float LeafCoverage(float4 sampleMask)
{
    return saturate(sampleMask.r - 2 * sampleMask.g - sampleMask.b);
}

float3 LeafGroup(float2 uv)
{
    float4 mask = SurfaceMask(uv);
    float leaf = LeafCoverage(mask);
    return float3(1, mask.a, Luminance(FilterSource(uv).rgb)) * leaf;
}

// A depth step or shadow inside the canopy needs support across a wider patch.
float CrownOverlap(float4 coverage, float4 luminance, SceneEdges edges, float shadowSide)
{
    float interior = smoothstep(2.0, 3.8, dot(coverage, 1.0));
    float light = Luminance(edges.neighborhood);
    float2 slope = CornerGradient(luminance - coverage * light);
    float split = smoothstep(0.18, 1.15, dot(slope, edges.lightDirection) / (light + 0.025));
    float fold = smoothstep(0.012, 0.085, abs(edges.silhouette)) * edges.coherence;
    return interior * split * max(fold, shadowSide) * smoothstep(0.22, 0.72, edges.alignment);
}

float4 CrownSketch(float2 uv, float4 surface, float4 nearLeaf, float4 nearLight,
                   SceneEdges edges, float pressure, float fade)
{
    // Compare the small outline with the shape of the whole spray around it.
    float2 r = _BlitTexture_TexelSize.xy * 5.5;
    float3 a = LeafGroup(uv - r);
    float3 b = LeafGroup(uv + float2(r.x, -r.y));
    float3 c = LeafGroup(uv + float2(-r.x, r.y));
    float3 d = LeafGroup(uv + r);
    float4 farLeaf = float4(a.x, b.x, c.x, d.x);
    float2 outer = CornerGradient(farLeaf);
    float2 inner = CornerGradient(nearLeaf);
    float continuity = smoothstep(0.12, 1.65, dot(outer, inner));
    float rim = smoothstep(0.35, 1.56, length(inner)) * (0.45 + 0.55 * continuity);
    float overlap = edges.overlap * edges.coherence;

    // Look for a sustained break in the light across a bough, ignoring isolated leaf flecks.
    float4 farLight = float4(a.y, b.y, c.y, d.y) - farLeaf * surface.a;
    float2 broad = CornerGradient(farLight);
    float2 local = CornerGradient((nearLight - surface.a) * nearLeaf);
    float seam = smoothstep(0.012, 0.24, dot(broad, local));
    float shade = smoothstep(0.05, 0.38, dot(farLight, 0.25));
    float groupLight = surface.a + dot((nearLight - surface.a) * nearLeaf, 0.11) + dot(farLight, 0.055);
    float shadow = (1 - smoothstep(0.32, 0.51, groupLight)) * 0.49 + 0.62 * shade;
    float breakLine = 1 - smoothstep(0.012, 0.059, abs(groupLight - 0.415));
    seam = max(seam, breakLine * smoothstep(0.08, 0.38, length(broad)));
    float edge = max(rim, 0.70 * overlap);
    float weight = smoothstep(0.05, 0.70, pressure + 0.18 * edge);

    float shadowSide = smoothstep(0.02, 0.14, edges.detail);
    float overlapMark = CrownOverlap(farLeaf, float4(a.z, b.z, c.z, d.z), edges, shadowSide);
    float accent = max(seam, 0.55 * edges.stroke * edges.alignment) * (1.65 + shade);
    accent = saturate(_DetailStrength * max(accent, 2.25 * overlapMark));
    shadow = max(shadow, accent * shadowSide * weight * 0.55 * _SurfaceStrengths.y);
    float ink = max(edge * (0.48 + 0.52 * weight), accent * weight);
    float width = max(edge * (0.48 + 0.52 * pressure), accent * (0.22 + 0.42 * pressure));
    float perspective = rsqrt(1 + max(0, edges.distance - 12) * 0.024);
    return float4(ink * fade, width * perspective, shadow * fade, 0.25);
}
