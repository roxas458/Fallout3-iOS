#include "RenderTelemetry.h"
#include <stdatomic.h>
static _Atomic uint64_t counts[7],peak,bc_peak,gpu_ns,gpu_count;
void fo3_render_event(unsigned e){if(e<7)atomic_fetch_add_explicit(&counts[e],1,memory_order_relaxed);}
void fo3_render_upload_peak(uint64_t bytes){
    uint64_t v=atomic_load_explicit(&peak,memory_order_relaxed);
    while(bytes>v&&!atomic_compare_exchange_weak_explicit(&peak,&v,bytes,memory_order_relaxed,memory_order_relaxed)){}
}
void fo3_render_bc_scratch_peak(uint64_t bytes){
    uint64_t v=atomic_load_explicit(&bc_peak,memory_order_relaxed);
    while(bytes>v&&!atomic_compare_exchange_weak_explicit(&bc_peak,&v,bytes,memory_order_relaxed,memory_order_relaxed)){}
}
void fo3_render_gpu_time(uint64_t ns){
    if(ns){atomic_fetch_add_explicit(&gpu_ns,ns,memory_order_relaxed);atomic_fetch_add_explicit(&gpu_count,1,memory_order_relaxed);}
}
FO3RenderStats fo3_render_stats(void){
    uint64_t n[7];for(unsigned i=0;i<7;i++)n[i]=atomic_load_explicit(&counts[i],memory_order_relaxed);
    return (FO3RenderStats){n[0],n[1],n[2],n[3],n[4],n[5],n[6],atomic_load_explicit(&peak,memory_order_relaxed),atomic_load_explicit(&bc_peak,memory_order_relaxed),atomic_load_explicit(&gpu_ns,memory_order_relaxed),atomic_load_explicit(&gpu_count,memory_order_relaxed)};
}
