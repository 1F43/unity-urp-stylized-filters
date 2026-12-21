// Applies stylized shading and outlines to the camera image.

Shader "Unity URP Stylized Filters/Cartoon"
{
    Properties
    {
        _Ink ("Outline color", Color) = (0.061, 0.048, 0.115, 1)
        [IntRange] _Width ("Maximum outline width (pixels)", Range(1, 6)) = 2
        _Range ("Outline range", Range(1, 1500)) = 220
        _Strength ("Outline strength", Range(0, 1)) = 0.78
        _DepthThreshold ("Silhouette threshold", Range(0.001, 0.15)) = 0.009
        _CreaseStrength ("Surface lines", Range(0, 1)) = 0.55
        _DetailStrength ("Detail lines", Range(0, 1)) = 0.32
        _Smoothing ("Surface smoothing", Range(0, 1)) = 0.12
        [IntRange] _Bands ("Shading levels", Range(3, 24)) = 5
        _BandStrength ("Shading strength", Range(0, 1)) = 0.75
        _Saturation ("Saturation", Range(0, 2)) = 1.08
        _ColoredInk ("Colored outlines", Range(0, 1)) = 0.9
        _Shading ("Cartoon shading", Range(0, 1)) = 0.85
        _BrightnessBoost ("Brightness boost", Range(0, 1.5)) = 0.35
        _Watercolor ("Watercolor shading", Range(0, 1)) = 0.3
        _ShadowTint ("Shadow color", Color) = (0.21, 0.19, 0.29, 1)
        _Grain ("Paper grain", Range(0, 0.08)) = 0.006
    }
    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" }
        HLSLINCLUDE
        #include "../Shaders/Filter.hlsl"
        CBUFFER_START(UnityPerMaterial)
            float4 _Ink, _ShadowTint;
            float _Width, _Range, _Strength, _DepthThreshold;
            float _CreaseStrength, _DetailStrength, _Smoothing;
            float _Bands, _BandStrength, _Saturation, _Grain, _BrightnessBoost;
            float _Shading, _ColoredInk, _Watercolor, _NightAmount;
            float4 _SurfaceStrengths;
        CBUFFER_END
        // Paired bilinear samples for the separable grass contour guide.
        static const float4 GrassOffset = float4(1.47, 3.42, 5.38, 7.34);
        static const float4 GrassWeight = float4(0.212, 0.139, 0.066, 0.023);
        ENDHLSL

        Pass
        {
            Name "Cartoon"
            ZWrite Off ZTest Always Cull Off
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment FilterFragment
            #pragma target 3.5
            #pragma multi_compile_fragment _ _GBUFFER_NORMALS_OCT
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareDepthTexture.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareNormalsTexture.hlsl"
            #include "../Surfaces/SurfaceMask.hlsl"
            #include "Watercolor.hlsl"

            #include "Ink.hlsl"

            float3 PaintedGrass(float3 pigment, float4 surface, float distance)
            {
                // Stretch the existing light and shade without cutting the field into bands.
                float height = 2 * surface.g - 1;
                float tips = smoothstep(0.52, 0.77, height) * (1 - smoothstep(7, 24, distance));
                float value = Luminance(pigment);
                float daylight = _Shading * (1 - _NightAmount) * smoothstep(0.10, 0.48, value);
                float light = smoothstep(0.41, 0.74, value);
                float3 tint = lerp(float3(-0.126, -0.08, -0.012), float3(0.045, 0.032, 0), light);
                tint += float3(0.087, 0.062, 0.014) * tips;
                if (HasGrassClump(surface))
                {
                    float tone = (surface.r - 0.5) * smoothstep(0.18, 0.62, height);
                    tint += float3(0.40, 0.29, 0.11) * tone;
                }
                return pigment * (1 + tint * daylight);
            }

            float3 PaintedLight(float2 uv, float3 pigment, float4 surface)
            {
                float depth = SampleSceneDepth(uv);
                float distance = IsPerspectiveProjection() ? LinearEyeDepth(depth, _ZBufferParams) : LinearDepthToEyeDepth(depth);
                float fade = 1 - smoothstep(_Range * 0.22, _Range, distance);
                if (fade <= 0 || distance >= _ProjectionParams.z * 0.995) return pigment;

                [branch] if (surface.g > 0 && surface.b == 0)
                    return lerp(pigment, PaintedGrass(pigment, surface, distance), fade);
                float crown = saturate(surface.r - 2 * surface.g - surface.b);
                float3 normal = SampleSceneNormals(uv);
                float facing = dot(normal, _MainLightPosition.xyz);
                float direct = smoothstep(-0.12, 0.62, facing);
                float sun = saturate(Luminance(_MainLightColor.rgb) * 4) * (1 - _NightAmount);

                // Use the exposure of the bough instead of lighting every leaf as a separate plane.
                float value = Luminance(pigment);
                float light = lerp(direct, smoothstep(0.28, 0.72, surface.a), crown);
                float form = (light - 0.5) * sun * (1 - surface.b);
                float shape = form * lerp(0.038, 0.092, crown);
                float level = (value + shape) * _Bands;
                float band = floor(level) + smoothstep(0.28, 0.72, frac(level));
                float delta = (band - level) / _Bands + shape;
                float amount = _Shading * fade * smoothstep(0.03, 0.24, value) * (1 - _NightAmount * 0.82);
                float3 color = pigment + delta * _BandStrength * amount;

                // Keep the cool darks, with yellow-green pigment on sunlit growth.
                float green = smoothstep(0.01, 0.12, min(pigment.g - pigment.r + 0.04, pigment.g - pigment.b));
                float lit = smoothstep(0.24, 0.64, value + form * 0.22);
                float3 shade = float3(0.018, -0.03, 0.006);
                float3 leaf = float3(0.058, 0.002, -0.028) * lerp(0.28, 1, crown);
                color += lerp(shade, leaf, lit) * green * crown * amount * sun;
                return max(0, color);
            }

            float3 CartoonShade(float2 uv, float3 pigment, float grain, float4 surface)
            {
                [branch] if (_Shading > 0)
                    pigment = PaintedLight(uv, pigment, surface);
                float tone = Luminance(pigment);

                float shade = saturate(1 - tone);
                float lift = smoothstep(0.025, 0.36, tone) * (1 - 0.62 * _NightAmount);
                float3 tint = sqrt(_ShadowTint.rgb) * shade * shade * lift * 0.65;
                float3 wash = pigment + tint * _BrightnessBoost;
                wash += (pigment - tone) * (_Saturation - 1) * _Shading;
                return max(0, wash + grain * _Grain * _Shading * lerp(1, 0.42, _NightAmount));
            }

            float PaperGrain(float2 uv)
            {
                float2 pixel = floor(uv * _BlitTexture_TexelSize.zw);
                float3 p = frac(pixel.xyx * float3(0.1031, 0.1030, 0.0973));
                p += dot(p, p.yzx + 33.33);
                return frac((p.x + p.y) * p.z) - 0.5;
            }

            float3 ApplyFilter(float2 uv, float3 source)
            {
                if (_Strength + _Shading + _BrightnessBoost + _Watercolor <= 0)
                    return source;

                float grain = PaperGrain(uv);
                float4 surface = 0;
                if (_Shading + _Strength > 0) surface = SurfaceMask(uv);
                bool blades = surface.g > 0 && surface.b == 0;
                float3 pigment = sqrt(max(0, source));
                float3 paint = pigment;
                [branch] if (_Watercolor > 0)
                    paint = lerp(paint, WatercolorWash(uv, pigment, _NightAmount), _Watercolor * (blades ? 0.35 : 1));
                [branch] if (_Shading > 0 && _Watercolor < 1 && !blades)
                {
                    float2 r = _BlitTexture_TexelSize.xy;
                    float3 mean = (FilterSource(uv - r).rgb + FilterSource(uv + r).rgb
                                 + FilterSource(uv + float2(r.x, -r.y)).rgb
                                 + FilterSource(uv + float2(-r.x, r.y)).rgb) * 0.25;
                    float3 difference = source - mean;
                    float smoothing = _Shading * _Smoothing * (1 - _Watercolor) / (1 + 42 * dot(difference, difference));
                    paint = sqrt(max(0, lerp(paint * paint, mean, smoothing)));
                }
                if (_Shading + _BrightnessBoost > 0)
                    paint = CartoonShade(uv, paint, grain, surface);
                [branch] if (_Strength > 0)
                    paint = DrawInk(uv, paint, surface);
                return paint * paint;
            }
            ENDHLSL
        }

        Pass
        {
            Name "Watercolor"
            ZWrite Off ZTest Always Cull Off
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment WashFragment
            #pragma target 3.5
            #include "Watercolor.hlsl"
            ENDHLSL
        }

        Pass
        {
            Name "SketchMask"
            ZWrite Off ZTest Always Cull Off
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment SketchFragment
            #pragma target 3.5
            #pragma multi_compile_fragment _ _GBUFFER_NORMALS_OCT
            #include "Sketch.hlsl"
            ENDHLSL
        }

        Pass
        {
            Name "SmoothSketch"
            ZWrite Off ZTest Always Cull Off
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment SmoothSketch
            #pragma target 3.5

            float4 SmoothSketch(Varyings input) : SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);
                float2 uv = input.texcoord;
                float2 pixel = _BlitTexture_TexelSize.xy;
                float2 r = 0.5 * pixel;
                float4 center = FilterSource(uv);
                float3 a = FilterSource(uv - r).rgb;
                float3 b = FilterSource(uv + float2(r.x, -r.y)).rgb;
                float3 c = FilterSource(uv + float2(-r.x, r.y)).rgb;
                float3 d = FilterSource(uv + r).rgb;
                float3 mean = (a + b + c + d) * 0.25;
                float2 slope = float2(Luminance(b + d - a - c), Luminance(c + d - a - b));
                float scale = 0.025 + Luminance(mean);
                float ripple = abs(Luminance(center.rgb - mean)) / scale;
                float edge = length(slope) / scale;
                float amount = smoothstep(0.13, 0.55, edge) * smoothstep(0.015, 0.13, ripple);
                [branch] if (amount > 0)
                {
                    // Only blend along the edge. A short mark with no continuation stays sharp.
                    float2 along = pixel * float2(-slope.y, slope.x) / max(0.0001, length(slope));
                    float3 pair = 0.5 * (FilterSource(uv - along).rgb + FilterSource(uv + along).rgb);
                    float jump = abs(Luminance(pair - mean)) / scale;
                    float follow = smoothstep(0.12, 0.8, edge) * (1 - smoothstep(0.24, 0.9, jump));
                    float blend = _Strength * _FilterWeight * amount * follow;
                    center.rgb = lerp(center.rgb, pair, blend * 0.46);
                }
                return center;
            }
            ENDHLSL
        }
    }
}
