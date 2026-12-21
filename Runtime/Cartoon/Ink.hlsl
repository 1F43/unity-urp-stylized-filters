// Calculates ink coverage for the sketch effect.

TEXTURE2D_X(_StylizedSketchMask);

float4 SketchAt(float2 uv)
{
    return SAMPLE_TEXTURE2D_X_LOD(_StylizedSketchMask, sampler_PointClamp, uv, 0);
}

float3 SurfacePigment(float2 origin, float kind)
{
    float3 pigment = sqrt(max(0, FilterSource(origin).rgb));
    float3 sum = pigment * 2;
    float total = 2;
    // Sample on the stroke's own side of a silhouette.
    [unroll] for (int i = 0; i < 4; i++)
    {
        float2 direction = float2(i < 2 ? -1 : 1, (i & 1) == 0 ? -1 : 1);
        float2 uv = origin + direction * _BlitTexture_TexelSize.xy;
        float3 tap = sqrt(max(0, FilterSource(uv).rgb));
        float3 difference = tap - pigment;
        float weight = abs(SketchAt(uv).a - kind) < 0.1 ? rcp(1 + 16 * dot(difference, difference)) : 0;
        sum += tap * weight;
        total += weight;
    }
    return sum / total;
}

float3 ColoredInk(float2 origin, float kind, float pressure, float rim)
{
    float3 pigment = SurfacePigment(origin, kind);
    float value = Luminance(pigment);
    float3 chroma = pigment - value;
    float shadow = 1 - smoothstep(0.11, 0.17, value);
    float edge = smoothstep(0, 1, rim);

    // Lean into the complementary hue where the light and dark inks meet.
    float3 accent = lerp(chroma.brg, chroma.gbr, smoothstep(-0.1, 0.1, chroma.r - chroma.b));
    float3 tint = lerp(chroma, accent, lerp(0.24, 0.08, edge) + 0.12 * shadow);
    float crossover = 4 * shadow * (1 - shadow);
    tint = lerp(tint, -chroma * 1.35, crossover);
    tint -= Luminance(tint);

    float contrast = max(0.17, value * 0.62) + 0.065 * pressure - 0.045 * edge;
    float shade = max(value * 0.22, value - contrast);
    float highlight = value + (0.22 + 0.05 * pressure - 0.03 * edge) * lerp(1, 0.65, _NightAmount);
    float tone = lerp(shade, highlight, shadow);
    float saturation = min(1.32, tone * 1.65 / max(0.08, value));
    float3 ink = saturate(tone + tint * saturation);
    if (abs(kind - 0.25) < 0.01)
        ink *= lerp(float3(0.54, 0.62, 0.74), 1, shadow);
    return ink;
}

float StrokeSigma(float width)
{
    return 0.40 + 0.26 * width;
}

float StrokeWidth(float pressure)
{
    return lerp(0.77, _Width, sqrt(saturate(pressure)));
}

float StrokeFalloff(float distanceSquared, float sigma)
{
    return exp2(-0.72135 * distanceSquared / (sigma * sigma));
}

float3 DrawContour(float2 uv, float3 paint, float4 center)
{
    float2 pixel = _BlitTexture_TexelSize.xy;
    float4 stroke = 0;
    float2 shade = 0;
    bool canopy = abs(center.a - 0.25) < 0.01;
    // Accumulate the ink's center, pressure and coverage with a normalized Gaussian.
    [unroll] for (int y = -3; y <= 3; y++)
    {
        [unroll] for (int x = -3; x <= 3; x++)
        {
            int dist2 = x * x + y * y;
            if (dist2 > 13) continue;
            [branch] if (dist2 > 5 && _Width <= 2) continue;
            float2 delta = float2(x, y);
            float4 tap = SketchAt(uv + pixel * delta);
            float width = StrokeWidth(tap.g);
            float sigma = StrokeSigma(width);
            float footprint = StrokeFalloff(dist2, sigma) * (1 - smoothstep(8, 16, float(dist2)));
            float amount = tap.a > 0.9 ? 0 : tap.r * saturate(width) * footprint * (0.39894 / sigma);
            stroke += amount * float4(delta, tap.g, 1);
            if (dist2 <= 2 && abs(center.a - tap.a) < 0.01)
                shade += exp2(-float(dist2)) * float2(tap.b, 1);
        }
    }
    float detail = shade.x / max(1, shade.y);
    if (canopy)
        paint *= 1 - detail * _Strength * float3(0.51, 0.42, 0.28);
    if (stroke.w < 0.001) return paint;

    float3 ink = sqrt(_Ink.rgb);
    [branch] if (_ColoredInk > 0)
    {
        float3 mean = stroke.xyz / stroke.w;
        float2 origin = uv + mean.xy * pixel;
        float rim = saturate(length(mean.xy) / max(1, StrokeWidth(mean.z) * 0.5));
        ink = lerp(ink, ColoredInk(origin, SketchAt(origin).a, mean.z, rim), _ColoredInk);
    }
    float pressure = saturate(stroke.z / stroke.w);
    // Give narrow strokes a solid core while retaining their soft outer edge.
    float weight = (1 - exp2(-3.5 * stroke.w)) * _Strength * lerp(0.92, 1, pressure);
    float moon = canopy ? 0 : detail * _Shading * _NightAmount * _DetailStrength * _Strength;
    return lerp(paint, ink, weight) + float3(0.12, 0.16, 0.22) * moon;
}

float2 TipStroke(float4 surface, float height)
{
    float taper = smoothstep(0.44, 0.71, height) * (1 - smoothstep(0.83, 1, height));
    float distance = (1 - surface.a) * (8 / 0.44);
    float width = lerp(0.5, _Width, 0.72 * taper);
    float mark = (1 - smoothstep(width - 0.5, width + 0.5, distance)) * taper;
    // Sunlit clumps get a short bright stroke in place of dark ink.
    float light = smoothstep(0.59, 0.79, surface.r);
    return mark * float2(1 - light, light);
}

float2 GrassRow(float2 uv, float2 fallback)
{
    float4 row = SAMPLE_TEXTURE2D_X_LOD(_StylizedSketchMask, sampler_LinearClamp, uv, 0);
    return row.a > 0.99 ? row.rg : fallback;
}

float GrassCrest(float2 uv, float2 center)
{
    float2 mean = 0.12 * center;
    float rise = 0;
    float bend = 0;
    [unroll] for (int i = 0; i < 4; ++i)
    {
        float y = GrassOffset[i];
        float2 offset = float2(0, y * _BlitTexture_TexelSize.y);
        float2 a = GrassRow(uv - offset, center);
        float2 b = GrassRow(uv + offset, center);
        mean += (a + b) * GrassWeight[i];
        rise += (b.r - a.r) * GrassWeight[i] * y;
        bend += (a.r + b.r - 2 * center.r) * GrassWeight[i] * y * y;
    }

    // Locate the steepest part of a light transition. A fixed brightness cutoff
    // would draw a closed ring around every darker patch in the meadow.
    const float variance = dot(GrassWeight * GrassOffset, 2 * GrassOffset);
    float curvature = bend - (mean.r - center.r) * variance;
    float across = (mean.g - 0.5) / 0.40;
    float slope = max(0.001, length(float2(across, rise)));
    float lean = abs(across) / slope;
    float pressure = smoothstep(0.012, 0.068, rise) * smoothstep(0.20, 0.65, rise / slope);
    pressure *= lerp(0.32, 1, smoothstep(0.03, 0.35, lean));
    float distance = abs(curvature) / max(0.001, abs(rise));
    float width = 0.5 * StrokeWidth(pressure);
    return pressure * (1 - smoothstep(width - 0.55, width + 0.55, distance));
}

float2 ClumpInk(float2 uv)
{
    float4 tap = SAMPLE_TEXTURE2D_X_LOD(_StylizedSketchMask, sampler_LinearClamp, uv, 0);
    return abs(tap.a - 0.94) < 0.02 ? 2 * tap.rg - 1 : 0;
}

// Nearby edges pointing the same way reinforce each other. Opposite sides
// of a thin blade cancel out, leaving the outer sweep of the clump.
float ClumpStroke(float2 uv, float2 center, float light)
{
    float2 r = _BlitTexture_TexelSize.xy * 0.72;
    float2 s = float2(r.x, -r.y);
    float2 neighbors = ClumpInk(uv + r) + ClumpInk(uv - r) + ClumpInk(uv + s) + ClumpInk(uv - s);
    float2 edge = (2 * center - 1) * 0.16 + neighbors * 0.21;
    // Let the line break on one side of a tip. Share the bias across the tuft.
    float bias = 1 - 2 * smoothstep(0.38, 0.62, light);
    float side = smoothstep(-0.22, 0.22, edge.x * bias);
    return smoothstep(0.065, 0.50, length(edge)) * lerp(0.46, 1, side);
}

float3 DrawGrass(float2 uv, float3 paint, float4 stroke, float4 surface)
{
    if (stroke.b == 0) return paint;
    float height = 2 * surface.g - 1;
    float2 marks = 0;
    [branch] if (HasGrassClump(surface))
    {
        marks = TipStroke(surface, height);
        marks.x = max(marks.x, ClumpStroke(uv, stroke.rg, surface.r));
    }
    else
        marks.x = GrassCrest(uv, stroke.rg);
    float3 ink = paint * lerp(float3(0.20, 0.23, 0.28), float3(0.25, 0.39, 0.51), _ColoredInk);
    float3 glint = paint * float3(0.62, 0.47, 0.22) * (1 - saturate(paint));
    return paint + ((ink - paint) * marks.x + glint * marks.y) * stroke.b * _Strength;
}

float3 DrawInk(float2 uv, float3 paint, float4 surface)
{
    float4 center = SketchAt(uv);
    float3 result = paint;
    [branch] if (center.a > 0.9)
        result = DrawGrass(uv, paint, center, surface);
    else
        result = DrawContour(uv, paint, center);
    return result;
}
