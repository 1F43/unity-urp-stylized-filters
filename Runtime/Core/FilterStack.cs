// Records enabled filters in camera order and shares frame inputs between them.

using System;
using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.RenderGraphModule;
using UnityEngine.Rendering.Universal;

namespace StylizedFilters
{
    public sealed class FilterStack : ScriptableRenderPass, IDisposable
    {
        private readonly Camera camera;
        private readonly UniversalAdditionalCameraData cameraData;
        private readonly List<FilterInstance> instances = new();
        private bool disposed;

        public ISurfaceProvider Surfaces { get; set; } = new ShaderSurfaceProvider();

        public FilterStack(Camera camera)
        {
            if (camera == null) throw new ArgumentNullException(nameof(camera));
            this.camera = camera;
            cameraData = camera.GetUniversalAdditionalCameraData();
            renderPassEvent = RenderPassEvent.AfterRenderingPostProcessing;
            requiresIntermediateTexture = true;
        }

        public FilterInstance Add(CameraFilter filter, int order = 0)
        {
            if (disposed) throw new ObjectDisposedException(nameof(FilterStack));
            if (filter == null) throw new ArgumentNullException(nameof(filter));
            var instance = new FilterInstance(this, filter, order);
            if (instances.Count == 0)
                RenderPipelineManager.beginCameraRendering += Enqueue;
            int index = instances.FindIndex(other => other.Order > order);
            instances.Insert(index < 0 ? instances.Count : index, instance);
            return instance;
        }

        internal void Remove(FilterInstance instance)
        {
            if (instances.Remove(instance) && instances.Count == 0)
                RenderPipelineManager.beginCameraRendering -= Enqueue;
        }

        public void Dispose()
        {
            disposed = true;
            while (instances.Count > 0)
                instances[instances.Count - 1].Dispose();
        }

        private void Enqueue(ScriptableRenderContext context, Camera renderingCamera)
        {
            if (renderingCamera != camera) return;
            bool active = false;
            var inputs = ScriptableRenderPassInput.None;
            foreach (var instance in instances)
            {
                if (!instance.Active) continue;
                active = true;
                inputs |= instance.Filter.RequiredInputs;
            }
            if (!active) return;
            ConfigureInput(inputs);
            cameraData.scriptableRenderer.EnqueuePass(this);
        }

        public override void RecordRenderGraph(RenderGraph graph, ContextContainer frameData)
        {
            var resources = frameData.Get<UniversalResourceData>();
            if (resources.isActiveTargetBackBuffer) return;

            var context = new FilterContext(graph, frameData, Surfaces);
            var source = resources.activeColorTexture;
            foreach (var instance in instances)
            {
                if (!instance.Active) continue;
                context.Begin(instance, source);
                source = instance.Filter.Render(context);
            }
            resources.cameraColor = source;
        }
    }
}
