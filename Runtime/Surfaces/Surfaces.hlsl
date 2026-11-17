// Encodes optional FilterSurface and FilterWater passes in a shared RGBA mask.

#ifndef STYLIZED_FILTER_SURFACES
#define STYLIZED_FILTER_SURFACES

half4 FilterGrass(half coverage, half height, half light)
{
    return half4(coverage, 0.5 + 0.5 * height, 0, 0.5 * light);
}

half4 FilterTurf(half coverage)
{
    return half4(0, 0.25 * coverage, 0, 0);
}

half4 FilterFoliage(half light)
{
    return half4(1, 0, 0, light);
}

half4 FilterBark()
{
    return half4(0, 0, 0, 1);
}

half4 FilterWater(half slope, half foam, float eyeDepth)
{
    return half4(slope, foam, 1, eyeDepth / (eyeDepth + 40));
}

#endif
