// Applies an ordered list of filter assets to a camera without a game-specific controller.

using System;
using UnityEngine;

namespace StylizedFilters
{
    [RequireComponent(typeof(Camera))]
    [DisallowMultipleComponent]
    public sealed class FilterCamera : MonoBehaviour
    {
        [SerializeField] private CameraFilter[] filters = Array.Empty<CameraFilter>();

        public FilterStack Stack { get; private set; }

        private void Reset()
        {
            var cartoon = Resources.Load<MaterialFilter>("StylizedFilters/Cartoon");
            if (cartoon) filters = new CameraFilter[] { cartoon };
        }

        private void OnEnable()
        {
            Stack = new FilterStack(GetComponent<Camera>());
            foreach (var filter in filters)
                if (filter != null) Stack.Add(filter);
        }

        private void OnDisable()
        {
            Stack?.Dispose();
            Stack = null;
        }
    }
}
