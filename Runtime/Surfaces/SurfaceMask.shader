// Supplies a mask for meshes whose materials have no dedicated surface pass.

Shader "Hidden/Unity URP Stylized Filters/Surface Mask"
{
    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" }
        ZWrite Off Cull Off ZTest Equal
        HLSLINCLUDE
        #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
        #include "Surfaces.hlsl"

        float2 _FilterHeight;

        struct Vertex
        {
            float3 position : POSITION;
            float3 normal : NORMAL;
            UNITY_VERTEX_INPUT_INSTANCE_ID
        };

        struct Surface
        {
            float4 clip : SV_POSITION;
            float3 world : TEXCOORD0;
            float height : TEXCOORD1;
            float3 normal : TEXCOORD2;
            UNITY_VERTEX_OUTPUT_STEREO
        };

        Surface Vert(Vertex input)
        {
            UNITY_SETUP_INSTANCE_ID(input);
            Surface output;
            UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(output);
            output.world = TransformObjectToWorld(input.position);
            output.clip = TransformWorldToHClip(output.world);
            output.normal = TransformObjectToWorldNormal(input.normal);
            #if defined(UNITY_INSTANCING_ENABLED)
                output.height = saturate((input.position.y - _FilterHeight.x) * _FilterHeight.y);
            #else
                output.height = saturate((output.world.y - unity_RendererBounds_Min.y) /
                    max(0.001, unity_RendererBounds_Max.y - unity_RendererBounds_Min.y));
            #endif
            return output;
        }
        half4 Directional(Surface s) : SV_Target
        {
            return FilterGrass(smoothstep(0.31, 0.59, s.height), s.height, 0.5 + 0.5 * s.normal.y);
        }
        half4 Clustered(Surface s) : SV_Target { return FilterFoliage(0.5 + 0.5 * s.normal.y); }
        half4 Simplified(Surface s) : SV_Target { return FilterBark(); }
        half4 Fluid(Surface s) : SV_Target
        {
            return FilterWater(0.5 + 0.5 * s.normal.x, 0, max(0, -TransformWorldToView(s.world).z));
        }
        ENDHLSL

        Pass
        {
            Name "Directional"
            HLSLPROGRAM
            #pragma target 3.5
            #pragma multi_compile_instancing
            #pragma vertex Vert
            #pragma fragment Directional
            ENDHLSL
        }
        Pass
        {
            Name "Clustered"
            HLSLPROGRAM
            #pragma target 3.5
            #pragma multi_compile_instancing
            #pragma vertex Vert
            #pragma fragment Clustered
            ENDHLSL
        }
        Pass
        {
            Name "Simplified"
            HLSLPROGRAM
            #pragma target 3.5
            #pragma multi_compile_instancing
            #pragma vertex Vert
            #pragma fragment Simplified
            ENDHLSL
        }
        Pass
        {
            Name "Fluid"
            ZTest LEqual
            HLSLPROGRAM
            #pragma target 3.5
            #pragma multi_compile_instancing
            #pragma vertex Vert
            #pragma fragment Fluid
            ENDHLSL
        }
    }
}
