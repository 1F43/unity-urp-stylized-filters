// Calculates ink coverage for the sketch effect.

TEXTURE2D_X(_StylizedSketchMask);

float4 SketchAt(float2 uv)
{
    return SAMPLE_TEXTURE2D_X_LOD(_StylizedSketchMask, sampler_PointClamp, uv, 0);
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
    float pressure = saturate(stroke.z / stroke.w);
    float weight = (1 - exp2(-1.95 * stroke.w)) * _Strength * lerp(0.79, 1, pressure);
    float moon = canopy ? 0 : detail * _Shading * _NightAmount * _DetailStrength * _Strength;
    return lerp(paint, ink, weight) + float3(0.12, 0.16, 0.22) * moon;
}

float3 DrawInk(float2 uv, float3 paint)
{
    return DrawContour(uv, paint, SketchAt(uv));
}
