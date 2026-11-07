// Defines a shared filter asset. Camera-specific settings live on the instance.

using UnityEngine;
using UnityEngine.Rendering.RenderGraphModule;
using UnityEngine.Rendering.Universal;

namespace StylizedFilters
{
    public abstract class CameraFilter : ScriptableObject
    {
        [SerializeField, Range(0, 1)] private float weight = 1;

        public float Weight => weight;
        public abstract ScriptableRenderPassInput RequiredInputs { get; }
        public abstract TextureHandle Render(FilterContext context);
    }
}
