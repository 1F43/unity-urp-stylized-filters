# Unity URP Stylized Filters

A small framework for creating and stacking custom post-processing filters in Unity URP. Each camera runs its own list of filters, passing the result of one to the next.

![A waterfall beneath a mountain, framed by trees and grass. Cartoon adds painted shading and fine outlines to the scene on the right.](Screenshots~/cartoon-comparison.jpg)

*Original (left) and the inZOI-inspired Cartoon filter (right).*

## Creating filters

- Assign a full-screen material to a [`MaterialFilter`](Runtime/Core/MaterialFilter.cs) asset for a single-pass effect.
- For custom render passes, derive from [`CameraFilter`](Runtime/Core/CameraFilter.cs). Declare the inputs you need in `RequiredInputs` and implement `Render(FilterContext)`.
- Add the assets to [`FilterCamera`](Runtime/Core/FilterCamera.cs) in the order you want them applied.

## Included filters

| Filter | How it works | Adjustable parameters |
| --- | --- | --- |
| **Cartoon** | Detects edges using depth, surface normals and color. Groups similar colors into painted patches and varies the strokes for grass, foliage and water. | Ink color, maximum line width, outline strength, shading levels, watercolor, brightness, saturation and grain |
| **Atmosphere** | Fades distant objects toward the scene’s fog color. | Haze strength |
