// Draws opaque and transparent passes into the same depth-tested surface mask.

using UnityEngine;
using UnityEngine.Experimental.Rendering;
using UnityEngine.Rendering;
using UnityEngine.Rendering.RendererUtils;
using UnityEngine.Rendering.RenderGraphModule;
using UnityEngine.Rendering.Universal;

namespace StylizedFilters
{
    public sealed class ShaderSurfaceProvider : ISurfaceProvider
    {
        private readonly ShaderTagId[] opaque, transparent;

        private sealed class MaskData
        {
            public RendererListHandle Opaque;
            public RendererListHandle Transparent;
        }

        public ShaderSurfaceProvider(string opaquePass = "FilterSurface", string transparentPass = "FilterWater")
        {
            opaque = new[] { new ShaderTagId(opaquePass) };
            transparent = new[] { new ShaderTagId(transparentPass) };
        }

        public TextureHandle Record(RenderGraph graph, ContextContainer frame)
        {
            var depth = frame.Get<UniversalResourceData>().cameraDepth;
            var desc = graph.GetTextureDesc(depth);
            desc.name = "Filter surfaces";
            desc.format = GraphicsFormat.R8G8B8A8_UNorm;
            desc.bindTextureMS = false;
            desc.clearBuffer = true;
            desc.clearColor = Color.clear;
            var mask = graph.CreateTexture(desc);
            var culling = frame.Get<UniversalRenderingData>().cullResults;
            var camera = frame.Get<UniversalCameraData>().camera;
            using var builder = graph.AddRasterRenderPass<MaskData>(desc.name, out var data);
            data.Opaque = graph.CreateRendererList(new RendererListDesc(opaque, culling, camera)
            {
                renderQueueRange = RenderQueueRange.opaque,
                sortingCriteria = SortingCriteria.CommonOpaque
            });
            data.Transparent = graph.CreateRendererList(new RendererListDesc(transparent, culling, camera)
            {
                renderQueueRange = RenderQueueRange.transparent,
                sortingCriteria = SortingCriteria.CommonTransparent
            });
            builder.UseRendererList(data.Opaque);
            builder.UseRendererList(data.Transparent);
            builder.SetRenderAttachment(mask, 0, AccessFlags.Write);
            builder.SetRenderAttachmentDepth(depth, AccessFlags.Read);
            builder.SetGlobalTextureAfterPass(mask, FilterContext.SurfaceTexture);
            builder.SetRenderFunc(static (MaskData pass, RasterGraphContext context) =>
            {
                context.cmd.DrawRendererList(pass.Opaque);
                context.cmd.DrawRendererList(pass.Transparent);
            });
            return mask;
        }
    }
}
