// Blends distant geometry toward the scene fog color.

using UnityEngine;
using UnityEngine.Rendering.RenderGraphModule;
using UnityEngine.Rendering.Universal;

namespace StylizedFilters
{
    [CreateAssetMenu(menuName = "Unity URP Stylized Filters/Atmosphere")]
    public sealed class AtmosphereFilter : CameraFilter
    {
        [SerializeField] private Material material;

        public override ScriptableRenderPassInput RequiredInputs => ScriptableRenderPassInput.Depth;

        public override TextureHandle Render(FilterContext context) =>
            material ? context.Apply(material) : context.Source;
    }
}
