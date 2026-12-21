# Unity URP Stylized Filters

A small framework for creating and stacking post-processing filters in Unity URP.

The inspiration came from *inZOI*’s filter system, which lets you switch the look of the whole game on the fly. I started with Cartoon, then built a shared base to see how different filters would look layered together.

*Original (left) and Cartoon (right).*

![A waterfall beneath a mountain, framed by trees and grass. Cartoon adds painted shading and fine outlines to the scene on the right.](assets/screenshots/cartoon-comparison.webp)

![Desert oasis with a flowering cactus, palms and red hills, before and after applying Cartoon.](assets/screenshots/cartoon-desert-oasis.webp)

![Snowland at dusk with snowy pines framing a pond and mountain ridge, before and after applying Cartoon.](assets/screenshots/cartoon-snowland-pines.webp)

## Creating filters

- Assign a full-screen material to a [`MaterialFilter`](Runtime/Core/MaterialFilter.cs) asset for a single-pass effect.
- For custom render passes, derive from [`CameraFilter`](Runtime/Core/CameraFilter.cs). Declare the inputs you need in `RequiredInputs` and implement `Render(FilterContext)`.
- Add the assets to [`FilterCamera`](Runtime/Core/FilterCamera.cs) in the order you want them applied.

## Included filters

| Filter | How it works | Adjustable parameters |
| --- | --- | --- |
| **Cartoon** | Detects edges using depth, surface normals and color. Groups similar colors into painted patches and varies the strokes for grass, foliage and water. | Ink color, maximum line width, outline strength, shading levels, watercolor, brightness, saturation and grain |
| **Atmosphere** | Fades distant objects toward the scene’s fog color. | Haze strength |
