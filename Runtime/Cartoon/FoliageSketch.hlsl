// Adds sketch strokes to vegetation.

float LeafCoverage(float4 sampleMask)
{
    return saturate(sampleMask.r - 2 * sampleMask.g - sampleMask.b);
}

float2 LeafGroup(float4 mask)
{
    float leaf = LeafCoverage(mask);
    return float2(leaf, mask.a * leaf);
}

float4 CrownSketch(float2 uv, float4 surface, float4 nearLeaf, float4 nearLight,
                   SceneEdges edges, float pressure, float fade)
{
    // Compare the small outline with the shape of the whole spray around it.
    float2 r = _BlitTexture_TexelSize.xy * 5.5;
    float2 a = LeafGroup(SurfaceMask(uv - r));
    float2 b = LeafGroup(SurfaceMask(uv + float2(r.x, -r.y)));
    float2 c = LeafGroup(SurfaceMask(uv + float2(-r.x, r.y)));
    float2 d = LeafGroup(SurfaceMask(uv + r));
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
    // Let the outside contour carry the weight, with shorter accents under overlapping sprays.
    float accent = max(seam, 0.55 * edges.stroke * edges.alignment) * _DetailStrength * (1.65 + shade);
    float ink = max(edge * (0.48 + 0.52 * weight), accent * weight);
    float width = max(edge * (0.48 + 0.52 * pressure), accent * 0.46 * pressure);
    float perspective = rcp(1 + max(0, edges.distance - 12) * 0.024);
    return float4(ink * fade, width * perspective, shadow * fade, 0.25);
}
