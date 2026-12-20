// Samples triangle shape and distribution once per shared submesh without copying vertex buffers.

using Unity.Burst;
using Unity.Collections;
using UnityEngine;
using UnityEngine.Rendering;

namespace StylizedFilters
{
    [BurstCompile]
    public static class MeshSurfaceDetector
    {
        private const int Samples = 64;

        public static DrawingBehavior Detect(Mesh mesh, int submesh)
        {
            if (!mesh || !mesh.isReadable || submesh < 0 || submesh >= mesh.subMeshCount)
                return DrawingBehavior.Standard;

            // Neither vegetation rule accepts fewer vertices than triangles.
            var part = mesh.GetSubMesh(submesh);
            if (part.topology != MeshTopology.Triangles || part.indexCount < 12 ||
                part.vertexCount < part.indexCount / 3 ||
                !mesh.HasVertexAttribute(VertexAttribute.Position) ||
                mesh.GetVertexAttributeFormat(VertexAttribute.Position) != VertexAttributeFormat.Float32 ||
                mesh.GetVertexAttributeDimension(VertexAttribute.Position) < 3)
                return DrawingBehavior.Standard;

            using var snapshot = Mesh.AcquireReadOnlyMeshData(mesh);
            var data = snapshot[0];
            int stream = mesh.GetVertexAttributeStream(VertexAttribute.Position);
            int offset = mesh.GetVertexAttributeOffset(VertexAttribute.Position) / 4;
            int stride = mesh.GetVertexBufferStride(stream) / 4;
            bool wide = mesh.indexFormat == IndexFormat.UInt32;
            var buffers = new TriangleBuffers
            {
                Vertices = data.GetVertexData<float>(stream),
                Small = wide ? default : data.GetIndexData<ushort>(),
                Large = wide ? data.GetIndexData<int>() : default,
                Offset = offset + part.baseVertex * stride,
                Stride = stride
            };
            return Classify(ref buffers, ref part) switch
            {
                Shape.Blades => DrawingBehavior.Directional,
                Shape.Leaves => DrawingBehavior.Clustered,
                _ => DrawingBehavior.Standard
            };
        }

        private struct TriangleBuffers
        {
            public NativeArray<float> Vertices;
            public NativeArray<ushort> Small;
            public NativeArray<int> Large;
            public int Offset, Stride;

            public Vector3 Position(int index)
            {
                int vertex = Large.IsCreated ? Large[index] : Small[index];
                int p = vertex * Stride + Offset;
                return new Vector3(Vertices[p], Vertices[p + 1], Vertices[p + 2]);
            }
        }

        private enum Shape { Other, Blades, Leaves }

        [BurstCompile(FloatMode = FloatMode.Strict)]
        private static Shape Classify(ref TriangleBuffers buffers, ref SubMeshDescriptor part)
        {
            int triangles = part.indexCount / 3;
            int count = Mathf.Min(Samples, triangles);
            int valid = 0, blades = 0, scattered = 0, steep = 0;
            float variation = 0;
            Vector3 previous = default;
            float span = part.bounds.size.sqrMagnitude;
            for (int i = 0; i < count; i++)
            {
                int first = part.indexStart + (int)((long)i * triangles / count) * 3;
                Vector3 a = buffers.Position(first);
                Vector3 b = buffers.Position(first + 1);
                Vector3 c = buffers.Position(first + 2);
                Vector3 ab = b - a, ac = c - a, bc = c - b;
                Vector3 normal = Vector3.Cross(ab, ac);
                float area = normal.magnitude;
                if (area < 1e-9f) continue;
                normal /= area;
                if (valid > 0) variation += 1 - Mathf.Abs(Vector3.Dot(normal, previous));
                previous = normal;
                valid++;
                float longest = Mathf.Max(ab.sqrMagnitude, Mathf.Max(ac.sqrMagnitude, bc.sqrMagnitude));
                float rise = Mathf.Max(a.y, Mathf.Max(b.y, c.y)) - Mathf.Min(a.y, Mathf.Min(b.y, c.y));
                if (rise * rise > 0.54f * longest && longest > 3.4f * area && Mathf.Abs(normal.y) < 0.65f)
                    blades++;
                if (longest < span * 0.18f) scattered++;
                if (Mathf.Abs(normal.y) < 0.8f) steep++;
            }

            // Parallel strips and solid, densely connected meshes are usually architecture or terrain.
            if (valid < 4 || variation < 0.08f * (valid - 1)) return Shape.Other;
            if (blades >= valid * 0.7f) return Shape.Blades;

            // A folded leaf can share five vertices across four triangles.
            // Require tilted faces too, so flat sprays of petals don't qualify.
            bool folded = part.vertexCount >= triangles * 1.25f && steep >= 2;
            if (valid >= 8 && scattered >= valid * 0.7f && variation > valid * 0.13f &&
                (part.vertexCount >= triangles * 1.3f || folded) && part.bounds.size.y > 0.03f * Mathf.Sqrt(span))
                return Shape.Leaves;
            return Shape.Other;
        }
    }
}
