// Selects supported bark contours and continuous shadow boundaries.

float BarkCoverage(float4 surface)
{
    return saturate(surface.w - surface.x - surface.y - surface.z);
}

float BarkStroke(float2 uv, SceneEdges edges)
{
    // A shadow boundary should continue along its tangent and across a wider patch.
    float2 n = edges.lightDirection;
    float2 reach = _BlitTexture_TexelSize.xy * 6.5;
    float2 across = n * reach;
    float2 along = float2(-n.y, n.x) * reach * 0.65;
    float3 lit = FilterSource(uv + across).rgb;
    float3 dark = FilterSource(uv - across).rgb;
    float span = Luminance(lit - dark);
    float sideA = Luminance(FilterSource(uv + across + along).rgb - FilterSource(uv - across + along).rgb);
    float sideB = Luminance(FilterSource(uv + across - along).rgb - FilterSource(uv - across - along).rgb);
    float scale = rcp(0.035 + Luminance(lit + dark) * 0.5);
    float sustained = min(span, 0.5 * (sideA + sideB)) * scale;
    float group = smoothstep(0.24, 0.68, sustained);
    group *= smoothstep(-0.12, 0.16, min(sideA, sideB) * scale);
    float position = Luminance(edges.neighborhood - dark) / max(0.0001, span);
    float trace = 1 - smoothstep(0.065, 0.215, abs(position - 0.34));
    // A hard change in light can skip the middle tone. Pick up its shaded lip.
    float shadowEdge = smoothstep(0.04, 0.18, edges.detail);
    float stroke = max(trace, max(shadowEdge, edges.stroke) * 0.76);
    return group * stroke * smoothstep(0.16, 0.57, edges.alignment) * smoothstep(0.035, 0.15, edges.contrast);
}
