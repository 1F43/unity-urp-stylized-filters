// Runs one full-screen material on a camera after URP post-processing.

using System;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.RenderGraphModule;
using UnityEngine.Rendering.RenderGraphModule.Util;
using UnityEngine.Rendering.Universal;

namespace StylizedFilters
{
    public sealed class FilterStack : ScriptableRenderPass, IDisposable
    {
        private readonly Camera camera;
        private readonly Material material;
        private readonly UniversalAdditionalCameraData cameraData;

        public FilterStack(Camera camera, Material material)
        {
            if (camera == null) throw new ArgumentNullException(nameof(camera));
            if (material == null) throw new ArgumentNullException(nameof(material));

            this.camera = camera;
            this.material = material;
            cameraData = camera.GetUniversalAdditionalCameraData();
            renderPassEvent = RenderPassEvent.AfterRenderingPostProcessing;
            requiresIntermediateTexture = true;
            RenderPipelineManager.beginCameraRendering += Enqueue;
        }

        public void Dispose()
        {
            RenderPipelineManager.beginCameraRendering -= Enqueue;
        }

        private void Enqueue(ScriptableRenderContext context, Camera renderingCamera)
        {
            if (renderingCamera == camera && cameraData && material)
                cameraData.scriptableRenderer.EnqueuePass(this);
        }

        public override void RecordRenderGraph(RenderGraph graph, ContextContainer frameData)
        {
            var resources = frameData.Get<UniversalResourceData>();
            if (resources.isActiveTargetBackBuffer || !material) return;

            var source = resources.activeColorTexture;
            var descriptor = graph.GetTextureDesc(source);
            descriptor.name = material.name;
            descriptor.clearBuffer = false;
            descriptor.msaaSamples = MSAASamples.None;
            var target = graph.CreateTexture(descriptor);
            var blit = new RenderGraphUtils.BlitMaterialParameters(source, target, material, 0);
            graph.AddBlitPass(blit, material.name);
            resources.cameraColor = target;
        }
    }
}
