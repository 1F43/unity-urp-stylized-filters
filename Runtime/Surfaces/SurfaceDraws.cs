// Submits visible fallback geometry in batches without touching its original materials.

using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Rendering;

namespace StylizedFilters
{
    internal sealed class SurfaceDraws
    {
        private static readonly int Height = Shader.PropertyToID("_FilterHeight");
        private readonly Plane[] planes = new Plane[6];
        private readonly Matrix4x4[] transforms = new Matrix4x4[256];
        private readonly MaterialPropertyBlock properties = new();
        private readonly Material mask = Resources.Load<Material>("StylizedFilters/SurfaceMask");
        private readonly bool instancing = SystemInfo.supportsInstancing;

        internal void Draw(RasterCommandBuffer cmd, Camera camera, List<SurfaceIndex.Draw> draws, bool water)
        {
            if (!mask) return;
            GeometryUtility.CalculateFrustumPlanes(camera, planes);
            SurfaceIndex.Draw batch = default;
            int count = 0;
            foreach (var entry in draws)
            {
                if ((entry.Behavior == DrawingBehavior.Fluid) != water) continue;
                var renderer = entry.Renderer;
                if (!renderer || !entry.Mesh || !renderer.enabled || renderer.forceRenderingOff ||
                    !renderer.gameObject.activeInHierarchy || renderer.shadowCastingMode == ShadowCastingMode.ShadowsOnly ||
                    (camera.cullingMask & (1 << renderer.gameObject.layer)) == 0 ||
                    entry.Submesh >= entry.Mesh.subMeshCount || !GeometryUtility.TestPlanesAABB(planes, renderer.bounds))
                    continue;

                if (count > 0 && (batch.Mesh != entry.Mesh || batch.Submesh != entry.Submesh ||
                    batch.Behavior != entry.Behavior || count == transforms.Length))
                {
                    Flush(cmd, batch, count);
                    count = 0;
                }
                if (renderer is SkinnedMeshRenderer || renderer.isPartOfStaticBatch || !instancing)
                {
                    cmd.DrawRenderer(renderer, mask, entry.Submesh, (int)entry.Behavior - 1);
                    continue;
                }
                batch = entry;
                transforms[count++] = renderer.localToWorldMatrix;
            }
            if (count > 0) Flush(cmd, batch, count);
        }

        private void Flush(RasterCommandBuffer cmd, SurfaceIndex.Draw entry, int count)
        {
            if (entry.Behavior == DrawingBehavior.Directional)
            {
                var bounds = entry.Mesh.GetSubMesh(entry.Submesh).bounds;
                if (bounds.size.y <= 0) bounds = entry.Mesh.bounds;
                properties.SetVector(Height, new Vector4(bounds.min.y, 1f / Mathf.Max(0.001f, bounds.size.y)));
            }
            cmd.DrawMeshInstanced(entry.Mesh, entry.Submesh, mask, (int)entry.Behavior - 1, transforms, count, properties);
        }
    }
}
