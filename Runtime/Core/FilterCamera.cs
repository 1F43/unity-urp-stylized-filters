// Applies the cartoon material while the camera is enabled.

using UnityEngine;

namespace StylizedFilters
{
    [RequireComponent(typeof(Camera))]
    [DisallowMultipleComponent]
    public sealed class FilterCamera : MonoBehaviour
    {
        private FilterStack stack;

        private void OnEnable()
        {
            var cartoon = Resources.Load<Material>("StylizedFilters/CartoonMaterial");
            if (cartoon) stack = new FilterStack(GetComponent<Camera>(), cartoon);
        }

        private void OnDisable()
        {
            stack?.Dispose();
            stack = null;
        }
    }
}
