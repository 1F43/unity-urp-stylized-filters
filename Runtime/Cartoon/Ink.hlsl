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

    float contrast = max(0.12, value * 0.40) + 0.046 * pressure - 0.038 * edge;
    float shade = max(value * 0.34, value - contrast);
    float highlight = value + (0.15 + 0.035 * pressure - 0.024 * edge) * lerp(1, 0.65, _NightAmount);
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
    return lerp(0.54, _Width, pressure);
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
            float amount = tap.a == 1 ? 0 : tap.r * saturate(width) * footprint * (0.39894 / sigma);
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
    float weight = (1 - exp2(-1.95 * stroke.w)) * _Strength * lerp(0.79, 1, pressure);
    float moon = canopy ? 0 : detail * _Shading * _NightAmount * _DetailStrength * _Strength;
    return lerp(paint, ink, weight) + float3(0.12, 0.16, 0.22) * moon;
}

float3 DrawInk(float2 uv, float3 paint)
{
    return DrawContour(uv, paint, SketchAt(uv));
}
