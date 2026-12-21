// Build a continuous guide across overlapping blades, without filtering the rendered color.

float ClumpSignal(float2 uv, float4 surface)
{
    // Let the lighting carry the outline as the mesh gives way to distant turf.
    float value = sqrt(saturate(Luminance(FilterSource(uv).rgb)));
    float tips = surface.g >= 0.49 ? 2 * surface.g - 1.55 : 0;
    return saturate(value + 0.16 * tips);
}

float GrassSample(float2 uv, float fallback)
{
    float4 tap = SurfaceMask(uv);
    return tap.g > 0 && tap.b == 0 ? ClumpSignal(uv, tap) : fallback;
}

float ClumpBoundary(float2 uv, float light, float height)
{
    float4 tap = SurfaceMask(uv);
    // A tuft can end against shorter grass or bare ground of the same color.
    // Trace the upper side of that overlap, even when both clumps are sunlit.
    float otherHeight = saturate(2 * tap.g - 1);
    float overlap = smoothstep(0.22, 0.64, height - otherHeight);
    float shade = HasGrassClump(tap) ? tap.r - light : 0;
    return max(smoothstep(0.10, 0.42, shade), overlap * (0.72 - 0.46 * light));
}

float2 ClumpEdge(float2 uv, float light, float height)
{
    float width = lerp(0.85, _Width, saturate(1.04 - light * 0.52));
    // Straddle pixel rows so a fine diagonal has continuous coverage.
    float2 x = _BlitTexture_TexelSize.xy * float2(width, 0.5);
    float2 y = _BlitTexture_TexelSize.xy * float2(-0.5, width);
    float2 a = float2(ClumpBoundary(uv - x, light, height), ClumpBoundary(uv - y, light, height));
    float2 b = float2(ClumpBoundary(uv + x, light, height), ClumpBoundary(uv + y, light, height));
    // Preserve the direction until the ink pass can merge adjacent edges.
    return a - b;
}

float4 GrassSketch(float2 uv, float4 surface)
{
    float distance = EyeDistance(uv);
    float fade = 1 - smoothstep(_Range * 0.5, _Range, distance);
    if (fade <= 0) return float4(0.5, 0.5, 0, 1);

    [branch] if (HasGrassClump(surface))
    {
        float height = 2 * surface.g - 1;
        float upper = smoothstep(0.20, 0.48, height);
        float pressure = upper * (1 - 0.20 * smoothstep(9, 68, distance));
        // Keep these pixels out of the row averages used for plain turf.
        return float4(0.5 + 0.5 * ClumpEdge(uv, surface.r, height), pressure * fade, 0.94);
    }

    // The sketch pass integrates across each row. Ink finishes the columns.
    float center = ClumpSignal(uv, surface);
    float mean = center * 0.12;
    float slope = 0;
    [unroll] for (int i = 0; i < 4; ++i)
    {
        float2 offset = float2(GrassOffset[i] * _BlitTexture_TexelSize.x, 0);
        float left = GrassSample(uv - offset, center);
        float right = GrassSample(uv + offset, center);
        mean += (right + left) * GrassWeight[i];
        slope += (right - left) * GrassWeight[i] * GrassOffset[i];
    }
    // Fade the root exclusion as blades become subpixel, keeping the actual foot clear.
    float height = 2 * surface.g - 1;
    float upper = smoothstep(0.1, 0.38, height);
    float distant = smoothstep(6, 23, distance);
    float coverage = surface.g < 0.49 ? saturate(surface.g * 4) :
        lerp(upper, smoothstep(0.01, 0.11, height), distant);
    coverage *= 1 - 0.15 * smoothstep(25, 100, distance);
    return float4(mean, 0.5 + slope * 0.40, coverage * fade, 1);
}
