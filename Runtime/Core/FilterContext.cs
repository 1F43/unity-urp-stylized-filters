// Supplies frame textures and records full-screen passes for the current filter.

using UnityEngine;
using UnityEngine.Experimental.Rendering;
using UnityEngine.Rendering;
using UnityEngine.Rendering.RenderGraphModule;
using UnityEngine.Rendering.RenderGraphModule.Util;
using UnityEngine.Rendering.Universal;

namespace StylizedFilters
{
    public sealed class FilterContext
    {
        public static readonly int SurfaceTexture = Shader.PropertyToID("_StylizedFilterSurfaces");
        private static readonly int Weight = Shader.PropertyToID("_FilterWeight");
        private readonly ISurfaceProvider provider;
        private TextureHandle surfaces;
        private ScriptableRenderPassInput inputs;

        internal FilterContext(RenderGraph graph, ContextContainer frame, ISurfaceProvider provider)
        {
            Graph = graph;
            Frame = frame;
            this.provider = provider;
        }

        public RenderGraph Graph { get; }
        public ContextContainer Frame { get; }
        public TextureHandle Source { get; private set; }
        public MaterialPropertyBlock Properties { get; private set; }

        internal void Begin(FilterInstance instance, TextureHandle source)
        {
            Source = source;
            Properties = instance.Properties;
            inputs = instance.Filter.RequiredInputs;
            instance.Prepare();
            Properties.SetFloat(Weight, Mathf.Clamp01(instance.Weight));
        }

        public TextureHandle Surfaces()
        {
            if (!surfaces.IsValid())
                surfaces = provider.Record(Graph, Frame);
            return surfaces;
        }

        public TextureHandle CreateTarget(string name, GraphicsFormat format = GraphicsFormat.None)
        {
            var descriptor = Graph.GetTextureDesc(Source);
            descriptor.name = name;
            descriptor.clearBuffer = false;
            descriptor.msaaSamples = MSAASamples.None;
            if (format != GraphicsFormat.None) descriptor.format = format;
            return Graph.CreateTexture(descriptor);
        }

        public TextureHandle Apply(Material material, int pass = 0, TextureHandle first = default,
            TextureHandle second = default)
        {
            var target = CreateTarget(material.name);
            using var builder = Blit(Source, target, material, pass, material.name);
            if (first.IsValid()) builder.UseTexture(first);
            if (second.IsValid()) builder.UseTexture(second);
            UseSceneInputs(builder);
            return target;
        }

        public IBaseRenderGraphBuilder Blit(TextureHandle source, TextureHandle destination,
            Material material, int pass, string name)
        {
            var parameters = new RenderGraphUtils.BlitMaterialParameters(source, destination, material, pass)
            {
                propertyBlock = Properties
            };
            return Graph.AddBlitPass(parameters, name, returnBuilder: true);
        }

        public void UseSceneInputs(IBaseRenderGraphBuilder builder)
        {
            var resources = Frame.Get<UniversalResourceData>();
            if ((inputs & ScriptableRenderPassInput.Depth) != 0)
                builder.UseTexture(resources.cameraDepthTexture);
            if ((inputs & ScriptableRenderPassInput.Normal) != 0)
                builder.UseTexture(resources.cameraNormalsTexture);
        }
    }
}
