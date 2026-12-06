#pragma once
#include <stdint.h>
typedef struct {uint64_t submissions,completed,failed,presented,without_drawable,decoded_textures,texture_failures,peak_upload,peak_bc_scratch,gpu_time_ns,gpu_timing_count;} FO3RenderStats;
enum {FO3_SUBMITTED,FO3_GPU_COMPLETED,FO3_GPU_FAILED,FO3_PRESENTED,FO3_NO_DRAWABLE,FO3_DECODED,FO3_TEXTURE_FAILED};
void fo3_render_event(unsigned event);
void fo3_render_upload_peak(uint64_t bytes);
FO3RenderStats fo3_render_stats(void);

void fo3_render_bc_scratch_peak(uint64_t bytes);
void fo3_render_gpu_time(uint64_t ns);
