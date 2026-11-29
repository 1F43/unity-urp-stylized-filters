// Separates shore contours from wave crests and foam.

void WaterStrokes(float4 surface, float4 a, float4 b, float4 c, float4 d, SceneEdges edges,
                  out float strength, out float width)
{
    float2 shore = float2(b.z + d.z - a.z - c.z, c.z + d.z - a.z - b.z);
    float boundary = smoothstep(0.45, 1.76, length(shore));
    // Water carries signed wave slope and foam in the same channels plants use for coverage.
    float2 dx = b.rg + d.rg - a.rg - c.rg;
    float2 dy = c.rg + d.rg - a.rg - b.rg;
    float2 change = sqrt(dx * dx + dy * dy) / 6;
    float2 band = abs(surface.rg - float2(0.63, 0.36));
    float2 marks = 1 - smoothstep(0.27, 1.25, band / max(change, 0.008));
    marks *= smoothstep(float2(0.004, 0.009), float2(0.023, 0.046), change);
    float crest = smoothstep(-0.38, 0.48, (dy.x + 0.32 * dx.x) / max(0.001, 6 * change.x));
    float wave = marks.x * crest * (1 - 0.85 * surface.g) * _CreaseStrength;
    float foam = max(marks.y, 0.52 * edges.stroke * edges.alignment) * _DetailStrength;
    float interior = max(0.89 * wave, 1.52 * foam) * smoothstep(0.52, 0.92, surface.z);
    strength = max(boundary * 0.79, interior);
    width = max(boundary * 0.46, 0.31 * interior);
}
