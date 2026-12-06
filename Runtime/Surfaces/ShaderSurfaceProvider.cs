// Draws registered passes and detected meshes into the same depth-tested surface mask.

using System.Collections.Generic;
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
        private readonly SurfaceIndex index;
        private SurfaceDraws fallback;

        public SurfaceRegistry Registry { get; }

        private sealed class MaskData
        {
            public RendererListHandle Opaque;
            public RendererListHandle Transparent;
            public Camera Camera;
            public SurfaceDraws Fallback;
            public List<SurfaceIndex.Draw> Draws;
        }

        public ShaderSurfaceProvider(string opaquePass = "FilterSurface", string transparentPass = "FilterWater")
        {
            Registry = new SurfaceRegistry(opaquePass, transparentPass);
            index = new SurfaceIndex(Registry);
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
            data.Draws = index.Update();
            data.Camera = camera;
            if (data.Draws.Count > 0) fallback ??= new SurfaceDraws();
            data.Fallback = fallback;
            data.Opaque = graph.CreateRendererList(new RendererListDesc(Registry.Opaque, culling, camera)
            {
                renderQueueRange = RenderQueueRange.opaque,
                sortingCriteria = SortingCriteria.CommonOpaque
            });
            data.Transparent = graph.CreateRendererList(new RendererListDesc(Registry.Transparent, culling, camera)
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
                if (pass.Draws.Count > 0)
                    pass.Fallback.Draw(context.cmd, pass.Camera, pass.Draws, false);
                context.cmd.DrawRendererList(pass.Transparent);
                if (pass.Draws.Count > 0)
                    pass.Fallback.Draw(context.cmd, pass.Camera, pass.Draws, true);
            });
            return mask;
        }
    }
}
