// Produces the shared surface mask described in Surfaces.hlsl.

using UnityEngine.Rendering;
using UnityEngine.Rendering.RenderGraphModule;

namespace StylizedFilters
{
    public interface ISurfaceProvider
    {
        // Publish the returned texture with SetGlobalTextureAfterPass and FilterContext.SurfaceTexture.
        TextureHandle Record(RenderGraph graph, ContextContainer frame);
    }
}
