// Draws a full-screen material with optional depth and normal inputs.

using UnityEngine;
using UnityEngine.Rendering.RenderGraphModule;
using UnityEngine.Rendering.Universal;

namespace StylizedFilters
{
    [CreateAssetMenu(menuName = "Unity URP Stylized Filters/Material")]
    public sealed class MaterialFilter : CameraFilter
    {
        [SerializeField] private Material material;
        [SerializeField] private bool depth;
        [SerializeField] private bool normals;

        public override ScriptableRenderPassInput RequiredInputs =>
            (depth ? ScriptableRenderPassInput.Depth : ScriptableRenderPassInput.None) |
            (normals ? ScriptableRenderPassInput.Normal : ScriptableRenderPassInput.None);

        public override TextureHandle Render(FilterContext context) =>
            material ? context.Apply(material) : context.Source;
    }
}
