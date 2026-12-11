// Discovers runtime meshes incrementally while a camera actually needs the surface mask.

using System.Collections.Generic;
using System.Diagnostics;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.SceneManagement;

namespace StylizedFilters
{
    internal sealed class SurfaceIndex
    {
        internal readonly struct Draw
        {
            public readonly Renderer Renderer;
            public readonly Mesh Mesh;
            public readonly int Submesh;
            public readonly DrawingBehavior Behavior;

            public Draw(Renderer renderer, Mesh mesh, int submesh, DrawingBehavior behavior)
            {
                Renderer = renderer;
                Mesh = mesh;
                Submesh = submesh;
                Behavior = behavior;
            }
        }

        // A registered material wins over the Water layer. A guessed material only applies after it.
        private readonly struct MaterialInfo
        {
            public readonly bool NativePass;
            public readonly DrawingBehavior? Registered;
            public readonly DrawingBehavior? Hint;

            public MaterialInfo(SurfaceRegistry registry, Material material)
            {
                var shader = material.shader;
                NativePass = !shader || registry.HasMask(shader);
                Registered = !NativePass && registry.TryMaterial(material, shader, out var behavior) ? behavior : null;
                Hint = NativePass || Registered.HasValue ? null : MaterialHint(material);
            }
        }

        private const int StepsPerFrame = 128;
        private static readonly long SliceTicks = Stopwatch.Frequency / 2500; // 0.4 ms
        private readonly List<GameObject> roots = new();
        private readonly List<Renderer> renderers = new();
        private readonly List<Material> materials = new();
        private readonly Dictionary<Material, MaterialInfo> hints = new();
        private readonly Dictionary<(Mesh, int), DrawingBehavior> geometry = new();
        private readonly List<(Mesh, int)> removed = new();
        private readonly SurfaceRegistry registry;
        private readonly int waterLayer = LayerMask.NameToLayer("Water");
        private readonly List<Draw> current = new(), discovered = new();
        private int scene, root, rendererIndex, count, version = -1, lastFrame = -1;
        private float nextScan;
        private bool scanning, changed;

        internal SurfaceIndex(SurfaceRegistry registry) => this.registry = registry;

        internal List<Draw> Update()
        {
            int frame = Time.frameCount;
            if (lastFrame == frame && version == registry.Version) return current;
            lastFrame = frame;
            if (version != registry.Version || (!scanning && Time.unscaledTime >= nextScan))
            {
                version = registry.Version;
                scanning = true;
                // An interrupted scan may already have overwritten part of the discovery list.
                // Keep its change flag until the next complete list is published.
                scene = root = rendererIndex = count = 0;
                roots.Clear();
                renderers.Clear();
                hints.Clear();
            }
            if (!scanning) return current;

            long deadline = Stopwatch.GetTimestamp() + SliceTicks;
            for (int i = 0; i < StepsPerFrame; i++)
            {
                if (!Advance())
                {
                    FinishScan();
                    break;
                }
                if ((i & 3) == 3 && Stopwatch.GetTimestamp() >= deadline) break;
            }
            return current;
        }

        private bool Advance()
        {
            if (rendererIndex < renderers.Count)
            {
                var renderer = renderers[rendererIndex++];
                if (renderer && (renderer is MeshRenderer || renderer is SkinnedMeshRenderer))
                    Inspect(renderer);
                return true;
            }

            if (root < roots.Count)
            {
                var obj = roots[root++];
                if (obj && obj.activeInHierarchy)
                {
                    // Unity traverses the hierarchy natively and fills our reusable list.
                    obj.GetComponentsInChildren(false, renderers);
                    rendererIndex = 0;
                }
                return true;
            }

            if (scene >= SceneManager.sceneCount) return false;
            var next = SceneManager.GetSceneAt(scene++);
            if (next.isLoaded)
            {
                next.GetRootGameObjects(roots);
                root = 0;
            }
            return true;
        }

        private void Inspect(Renderer renderer)
        {
            renderer.GetSharedMaterials(materials);
            Mesh mesh = null;
            for (int slot = 0; slot < materials.Count; slot++)
            {
                var material = materials[slot];
                if (!material) continue;
                if (!hints.TryGetValue(material, out var info))
                    hints[material] = info = new MaterialInfo(registry, material);
                if (info.NativePass) continue;

                DrawingBehavior? behavior = registry.TryRenderer(renderer, slot, out var assigned)
                    ? assigned : info.Registered;
                behavior ??= registry.Detect(renderer, slot, material);
                if (!behavior.HasValue)
                    behavior = renderer.gameObject.layer == waterLayer ? DrawingBehavior.Fluid : info.Hint;
                if (behavior == DrawingBehavior.Standard) continue;
                if (!mesh)
                {
                    mesh = renderer is SkinnedMeshRenderer skin ? skin.sharedMesh :
                        renderer.TryGetComponent<MeshFilter>(out var filter) ? filter.sharedMesh : null;
                    if (!mesh) return;
                }
                if (slot >= mesh.subMeshCount) break;
                behavior ??= Detect(mesh, slot);
                if (behavior != DrawingBehavior.Standard)
                    Record(new Draw(renderer, mesh, slot, behavior.Value));
            }
        }

        private DrawingBehavior Detect(Mesh mesh, int slot)
        {
            if (!geometry.TryGetValue((mesh, slot), out var behavior))
                geometry[(mesh, slot)] = behavior = MeshSurfaceDetector.Detect(mesh, slot);
            return behavior;
        }

        // Keep discovery order separate from batch order so unchanged scans can skip sorting.
        private void Record(Draw draw)
        {
            if (count == discovered.Count)
            {
                discovered.Add(draw);
                changed = true;
            }
            else
            {
                var old = discovered[count];
                if (!ReferenceEquals(old.Renderer, draw.Renderer) || !ReferenceEquals(old.Mesh, draw.Mesh) ||
                    old.Submesh != draw.Submesh || old.Behavior != draw.Behavior)
                {
                    discovered[count] = draw;
                    changed = true;
                }
            }
            count++;
        }

        private void FinishScan()
        {
            if (count < discovered.Count)
            {
                discovered.RemoveRange(count, discovered.Count - count);
                changed = true;
            }
            if (changed)
            {
                current.Clear();
                current.AddRange(discovered);
                current.Sort(Compare);
                changed = false;
            }
            scanning = false;
            nextScan = Time.unscaledTime + 1;
            PruneMeshes();
        }

        private static DrawingBehavior? MaterialHint(Material material)
        {
            if (material.HasProperty("_WaveSpeed") && (material.HasProperty("_WaveHeight") ||
                material.HasProperty("_FoamStrength"))) return DrawingBehavior.Fluid;
            switch (material.GetTag("RenderType", false, ""))
            {
                case "Grass": case "GrassBillboard": return DrawingBehavior.Directional;
                case "TreeLeaf": case "TreeTransparentCutout": return DrawingBehavior.Clustered;
                case "TreeBark": return DrawingBehavior.Simplified;
            }
            return material.renderQueue >= (int)RenderQueue.Transparent ? DrawingBehavior.Standard : null;
        }

        private void PruneMeshes()
        {
            removed.Clear();
            foreach (var key in geometry.Keys)
                if (!key.Item1) removed.Add(key);
            foreach (var key in removed) geometry.Remove(key);
        }

        private static int Compare(Draw a, Draw b)
        {
            int result = ((int)a.Behavior).CompareTo((int)b.Behavior);
            if (result == 0) result = a.Mesh.GetHashCode().CompareTo(b.Mesh.GetHashCode());
            return result == 0 ? a.Submesh.CompareTo(b.Submesh) : result;
        }
    }
}
