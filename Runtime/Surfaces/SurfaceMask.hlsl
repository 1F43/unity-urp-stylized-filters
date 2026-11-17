// Reads the coverage and lighting written by surface passes.

#ifndef STYLIZED_FILTER_MASK
#define STYLIZED_FILTER_MASK

TEXTURE2D_X(_StylizedFilterSurfaces);

float4 SurfaceMask(float2 uv)
{
    return SAMPLE_TEXTURE2D_X_LOD(_StylizedFilterSurfaces, sampler_LinearClamp, uv, 0);
}

#endif
