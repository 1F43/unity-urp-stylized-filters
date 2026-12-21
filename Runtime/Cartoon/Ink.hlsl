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
    // Give narrow strokes a solid core while retaining their soft outer edge.
    float weight = (1 - exp2(-3.5 * stroke.w)) * _Strength * lerp(0.92, 1, pressure);
    float moon = canopy ? 0 : detail * _Shading * _NightAmount * _DetailStrength * _Strength;
    return lerp(paint, ink, weight) + float3(0.12, 0.16, 0.22) * moon;
}

float GrassMass(float2 uv)
{
    float4 tap = SAMPLE_TEXTURE2D_X_LOD(_StylizedSketchMask, sampler_LinearClamp, uv, 0);
    return tap.r * smoothstep(0.80, 0.99, tap.a);
}

float3 DrawGrass(float2 uv, float3 paint, float4 center)
{
    if (center.b == 0) return paint;
    float2 x = float2(_BlitTexture_TexelSize.x, 0) * 1.75;
    float2 y = float2(0, _BlitTexture_TexelSize.y) * 1.75;
    float4 sides = float4(GrassMass(uv - x), GrassMass(uv + x), GrassMass(uv - y), GrassMass(uv + y));
    float4 corners = float4(GrassMass(uv - x - y), GrassMass(uv + x - y),
                            GrassMass(uv - x + y), GrassMass(uv + x + y));
    float mass = (4 * center.r + dot(sides, 2) + dot(corners, 1)) / 16;
    float2 diagonal = float2(corners.y + corners.w - corners.x - corners.z,
                             corners.z + corners.w - corners.x - corners.y);
    // A tuft boundary continues across both diagonals. A narrow, isolated tip rarely does.
    float2 across = sides.yw - sides.xz;
    float slope = length(2 * across + diagonal) * 0.25;
    float continuity = smoothstep(0.03, 0.48, dot(across, diagonal));
    float support = smoothstep(0.11, 0.55, slope) * lerp(0.24, 0.88, continuity);
    float pressure = support * (1 - 0.42 * center.g);
    float offset = abs(mass - 0.38) * 3.5 / max(0.19, slope);
    float sigma = StrokeSigma(StrokeWidth(pressure));
    float lineWeight = StrokeFalloff(offset * offset, sigma) * support * 0.86;

    float tuft = smoothstep(0.22, 0.67, mass);
    float shade = 1 - smoothstep(0.13, 0.68, center.g);
    float tip = smoothstep(0.48, 1, center.g);
    float3 ink = paint * lerp(float3(0.31, 0.42, 0.47), float3(0.41, 0.57, 0.66), _ColoredInk);
    float3 glint = paint * float3(0.46, 0.38, 0.21) * (1 - saturate(paint));
    float3 body = paint + tuft * (glint * tip - paint * float3(0.44, 0.34, 0.19) * shade);
    return lerp(paint, lerp(body, ink, lineWeight), center.b * _Strength);
}

float3 DrawInk(float2 uv, float3 paint)
{
    float4 center = SketchAt(uv);
    float3 result = paint;
    [branch] if (center.a == 1)
        result = DrawGrass(uv, paint, center);
    else
        result = DrawContour(uv, paint, center);
    return result;
}
