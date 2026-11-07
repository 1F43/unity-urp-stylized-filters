// Keeps overrides independent for each use of a filter, even on the same camera.

using System;
using UnityEngine;

namespace StylizedFilters
{
    public sealed class FilterInstance : IDisposable
    {
        private readonly FilterStack stack;

        internal FilterInstance(FilterStack stack, CameraFilter filter, int order)
        {
            this.stack = stack;
            Filter = filter;
            Weight = filter.Weight;
            Order = order;
        }

        public CameraFilter Filter { get; }
        public MaterialPropertyBlock Properties { get; } = new();
        public float Weight { get; set; }
        public bool Enabled { get; set; } = true;
        public event Action<MaterialPropertyBlock> Preparing;
        internal int Order { get; }
        internal bool Active => Enabled && Weight > 0 && Filter != null;

        internal void Prepare() => Preparing?.Invoke(Properties);

        public void SetFloat(int property, float value) => Properties.SetFloat(property, value);

        public void Dispose()
        {
            Preparing = null;
            stack.Remove(this);
        }
    }
}
