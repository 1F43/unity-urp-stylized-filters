// Draws a full-screen material.

using UnityEngine;
using UnityEngine.Rendering.RenderGraphModule;
using UnityEngine.Rendering.Universal;

namespace StylizedFilters
{
    [CreateAssetMenu(menuName = "Unity URP Stylized Filters/Material")]
    public sealed class MaterialFilter : CameraFilter
    {
        [SerializeField] private Material material;

        public override ScriptableRenderPassInput RequiredInputs => ScriptableRenderPassInput.None;

        public override TextureHandle Render(FilterContext context) =>
            material ? context.Apply(material) : context.Source;
    }
}
