// Groups nearby blades and follows the light across distant grass.

float TuftMask(float2 uv)
{
    float4 mask = SurfaceMask(uv);
    return mask.r * smoothstep(0.25, 0.69, mask.g) * (1 - mask.b);
}

float GrassLight(float2 uv, float fallback)
{
    float4 surface = SurfaceMask(uv);
    float grass = saturate(4 * surface.g) * (1 - surface.b);
    return lerp(fallback, Luminance(FilterSource(uv).rgb), grass);
}

float3 DistantGrass(float2 uv)
{
    // Compare a group of blades to the surrounding meadow, excluding other materials.
    float2 pixel = _BlitTexture_TexelSize.xy;
    float2 x = float2(pixel.x, 0);
    float2 y = float2(0, pixel.y);
    float center = Luminance(FilterSource(uv).rgb);
    float2 r = 1.5 * pixel;
    float4 close = float4(GrassLight(uv - r, center), GrassLight(uv + float2(r.x, -r.y), center),
                          GrassLight(uv + float2(-r.x, r.y), center), GrassLight(uv + r, center));
    float group = (center + dot(close, 1)) * 0.2;
    float4 field = float4(GrassLight(uv - x * 6.5, group), GrassLight(uv + x * 6.5, group),
                          GrassLight(uv - y * 6.5, group), GrassLight(uv + y * 6.5, group));
    float average = dot(field, 0.25);
    float scale = rcp(0.055 + 0.5 * (average + group));
    float shade = (average - group) * scale;
    float2 slope = (field.yw - field.xz) * scale;
    float agreement = smoothstep(0, 0.045, dot(slope, CornerGradient(close) * scale));
    float mass = smoothstep(-0.15, 0.24, shade);
    float light = 1 - smoothstep(-0.20, 0.20, shade);
    // A dark spot surrounded by brighter grass has depth but no shared edge.
    float edge = smoothstep(0.05, 0.38, length(slope) - 1.25 * abs(shade));
    float pressure = edge * smoothstep(-0.13, 0.025, shade) * (0.17 + 0.50 * agreement);
    return float3(mass, light, pressure);
}

float2 NearbyTufts(float2 uv, float4 surface, float height)
{
    float2 x = float2(_BlitTexture_TexelSize.x, 0) * 1.5;
    float2 y = float2(0, _BlitTexture_TexelSize.y) * 1.5;
    float sides = TuftMask(uv - x) + TuftMask(uv + x) + TuftMask(uv - y) + TuftMask(uv + y);
    float corners = TuftMask(uv - x - y) + TuftMask(uv + x - y)
                  + TuftMask(uv - x + y) + TuftMask(uv + x + y);
    float mass = (surface.r + sides + corners) / 9;
    float face = smoothstep(0.06, 0.45, surface.a);
    float light = 0.72 * face + 0.28 * smoothstep(0.62, 0.96, height);
    return float2(mass, light);
}

float4 GrassSketch(float2 uv, float4 surface)
{
    float distance = EyeDistance(uv);
    float fade = 1 - smoothstep(_Range * 0.5, _Range, distance);
    float blend = smoothstep(7, 25, distance);
    bool turf = surface.g < 0.49;
    float height = 2 * surface.g - 1;
    if (fade <= 0 || (!turf && height < 0.31 && blend <= 0)) return float4(0, 0, 0, 1);

    float3 strokes = float3(0, 0, 1);
    [branch] if (blend < 1 && !turf)
        strokes.xy = NearbyTufts(uv, surface, height);
    [branch] if (blend > 0)
        strokes = lerp(strokes, DistantGrass(uv), blend);

    // Distant turf uses the low green range. Mesh grass keeps its roots clear at every distance.
    float coverage = turf ? saturate(surface.g * 4) : smoothstep(0.51, 0.65, height);
    return float4(strokes.xy, coverage * fade * strokes.z, 1);
}
