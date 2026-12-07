// Maps renderers, submeshes and procedural drawing passes to drawing behaviors for one provider.

using System;
using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Rendering;

namespace StylizedFilters
{
    // Nonstandard values follow the fallback pass order in SurfaceMask.shader.
    public enum DrawingBehavior
    {
        Standard,     // Ordinary depth, normal and contrast edges.
        Directional,  // Taper strokes along upright forms and group them at distance.
        Clustered,    // Follow the silhouette and light of a group.
        Simplified,   // Suppress texture edges and keep a few interior marks.
        Fluid         // Follow flowing detail and transparent depth.
    }

    // Return null to let the next detector or the built-in classifier decide.
    public delegate DrawingBehavior? SurfaceDetector(Renderer renderer, int submesh, Material material);

    public sealed class SurfaceRegistry
    {
        private readonly Dictionary<(Renderer, int), DrawingBehavior> renderers = new();
        private readonly Dictionary<Material, DrawingBehavior> materials = new();
        private readonly Dictionary<Shader, DrawingBehavior> shaders = new();
        private readonly Dictionary<Shader, bool> native = new();
        private readonly List<SurfaceDetector> detectors = new();
        private static readonly ShaderTagId LightMode = new("LightMode");
        internal ShaderTagId[] Opaque;
        internal ShaderTagId[] Transparent;
        internal int Version { get; private set; }

        internal SurfaceRegistry(string opaque, string transparent)
        {
            Opaque = new[] { new ShaderTagId(opaque) };
            Transparent = new[] { new ShaderTagId(transparent) };
        }

        public void Register(SurfaceDetector detector)
        {
            if (detector == null) throw new ArgumentNullException(nameof(detector));
            if (detectors.Contains(detector)) return;
            detectors.Add(detector);
            Version++;
        }

        public void Unregister(SurfaceDetector detector)
        {
            if (detectors.Remove(detector)) Version++;
        }

        internal DrawingBehavior? Detect(Renderer renderer, int slot, Material material)
        {
            for (int i = 0; i < detectors.Count; i++)
            {
                var result = detectors[i](renderer, slot, material);
                if (result.HasValue) return result;
            }
            return null;
        }

        public void Register(Renderer renderer, DrawingBehavior behavior, int submesh = -1)
        {
            if (!renderer) throw new ArgumentNullException(nameof(renderer));
            renderers[(renderer, submesh)] = behavior;
            Version++;
        }

        public void Register(Material material, DrawingBehavior behavior)
        {
            if (!material) throw new ArgumentNullException(nameof(material));
            materials[material] = behavior;
            Version++;
        }

        public void Register(Shader shader, DrawingBehavior behavior)
        {
            if (!shader) throw new ArgumentNullException(nameof(shader));
            shaders[shader] = behavior;
            Version++;
        }

        // Indirect draws have no Renderer. Include their original vertex and mask passes by LightMode.
        public void RegisterPass(Shader shader, DrawingBehavior behavior, string lightMode)
        {
            Register(shader, behavior);
            var tag = new ShaderTagId(lightMode);
            if (behavior == DrawingBehavior.Fluid) AddTag(ref Transparent, tag);
            else AddTag(ref Opaque, tag);
            native.Clear();
        }

        private static void AddTag(ref ShaderTagId[] tags, ShaderTagId tag)
        {
            if (Array.IndexOf(tags, tag) >= 0) return;
            Array.Resize(ref tags, tags.Length + 1);
            tags[tags.Length - 1] = tag;
        }

        public void Unregister(Renderer renderer, int submesh = -1)
        {
            if (renderers.Remove((renderer, submesh))) Version++;
        }

        public void Unregister(Material material)
        {
            if (materials.Remove(material)) Version++;
        }

        public void Unregister(Shader shader)
        {
            if (shaders.Remove(shader)) Version++;
        }

        public bool TryGet(Renderer renderer, int submesh, Material material, out DrawingBehavior behavior)
        {
            if (TryRenderer(renderer, submesh, out behavior)) return true;
            return material && TryMaterial(material, material.shader, out behavior);
        }

        internal bool TryRenderer(Renderer renderer, int submesh, out DrawingBehavior behavior)
        {
            behavior = default;
            return renderers.Count != 0 && (renderers.TryGetValue((renderer, submesh), out behavior) ||
                                            renderers.TryGetValue((renderer, -1), out behavior));
        }

        internal bool TryMaterial(Material material, Shader shader, out DrawingBehavior behavior) =>
            materials.TryGetValue(material, out behavior) || shaders.TryGetValue(shader, out behavior);

        internal bool HasMask(Shader shader)
        {
            if (native.TryGetValue(shader, out bool found)) return found;
            for (int i = 0; i < shader.passCount; i++)
            {
                var tag = shader.FindPassTagValue(i, LightMode);
                if (Array.IndexOf(Opaque, tag) >= 0 || Array.IndexOf(Transparent, tag) >= 0)
                    return native[shader] = true;
            }
            return native[shader] = false;
        }
    }
}
