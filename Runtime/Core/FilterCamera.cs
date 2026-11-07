// Starts the camera stack with a cartoon filter.

using UnityEngine;

namespace StylizedFilters
{
    [RequireComponent(typeof(Camera))]
    [DisallowMultipleComponent]
    public sealed class FilterCamera : MonoBehaviour
    {
        public FilterStack Stack { get; private set; }

        private void OnEnable()
        {
            Stack = new FilterStack(GetComponent<Camera>());
            var cartoon = Resources.Load<MaterialFilter>("StylizedFilters/Cartoon");
            if (cartoon) Stack.Add(cartoon);
        }

        private void OnDisable()
        {
            Stack?.Dispose();
            Stack = null;
        }
    }
}
