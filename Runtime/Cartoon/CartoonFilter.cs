// Builds the optional contour texture, then composites the picture.

using UnityEngine;
using UnityEngine.Experimental.Rendering;
using UnityEngine.Rendering.RenderGraphModule;
using UnityEngine.Rendering.Universal;

namespace StylizedFilters
{
    [CreateAssetMenu(menuName = "Unity URP Stylized Filters/Cartoon")]
    public sealed class CartoonFilter : CameraFilter
    {
        private static readonly int Strength = Shader.PropertyToID("_Strength");
        private static readonly int Shading = Shader.PropertyToID("_Shading");
        private static readonly int Sketch = Shader.PropertyToID("_StylizedSketchMask");
        public static readonly int NightAmount = Shader.PropertyToID("_NightAmount");

        [SerializeField] private Material material;
        private static readonly int StrokeStrengths = Shader.PropertyToID("_SurfaceStrengths");

        [SerializeField, Range(0, 1)] private float directionalStrength = 1;
        [SerializeField, Range(0, 1)] private float clusteredStrength = 1;
        [SerializeField, Range(0, 1)] private float simplifiedStrength = 1;
        [SerializeField, Range(0, 1)] private float fluidStrength = 1;

        public override ScriptableRenderPassInput RequiredInputs =>
            ScriptableRenderPassInput.Depth | ScriptableRenderPassInput.Normal;

        public override TextureHandle Render(FilterContext context)
        {
            if (!material) return context.Source;
            var settings = context.Properties;
            bool outlines = Amount(Strength) > 0;
            var surfaces = outlines || Amount(Shading) > 0 ? context.Surfaces() : TextureHandle.nullHandle;
            var sketch = outlines ? RecordSketch(context, surfaces) : TextureHandle.nullHandle;
            var result = context.CreateTarget("Paint and ink");
            using (var paint = context.Blit(context.Source, result, material, 0, "Paint and ink"))
            {
                context.UseSceneInputs(paint);
                if (surfaces.IsValid()) paint.UseTexture(surfaces);
                if (sketch.IsValid()) paint.UseTexture(sketch);
            }
            return result;

            float Amount(int id) => settings.HasFloat(id) ? settings.GetFloat(id) : material.GetFloat(id);
        }

        private TextureHandle RecordSketch(FilterContext context, TextureHandle surfaces)
        {
            context.Properties.SetVector(StrokeStrengths, new Vector4(
                directionalStrength, clusteredStrength, simplifiedStrength, fluidStrength));
            var sketch = context.CreateTarget("Sketch contours", GraphicsFormat.R8G8B8A8_UNorm);
            using var pass = context.Blit(context.Source, sketch, material, material.FindPass("SketchMask"), "Sketch contours");
            context.UseSceneInputs(pass);
            pass.UseTexture(surfaces);
            pass.SetGlobalTextureAfterPass(sketch, Sketch);
            return sketch;
        }
    }
}
