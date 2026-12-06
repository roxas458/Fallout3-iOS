#include "AudioTelemetry.h"
#include <stdatomic.h>
static _Atomic uint64_t events[FO3_AUDIO_EVENT_COUNT],frames,bad,decoded;
void fo3_audio_event(unsigned e){if(e<FO3_AUDIO_EVENT_COUNT)atomic_fetch_add_explicit(&events[e],1,memory_order_relaxed);}
void fo3_audio_frames(uint64_t n,int valid){atomic_fetch_add_explicit(valid?&frames:&bad,valid?n:1,memory_order_relaxed);}
void fo3_audio_vorbis_bytes(uint64_t n){atomic_fetch_add_explicit(&decoded,n,memory_order_relaxed);}
FO3AudioStats fo3_audio_stats(void){
    FO3AudioStats s={0};
    for(unsigned i=0;i<FO3_AUDIO_EVENT_COUNT;i++)s.events[i]=atomic_load_explicit(&events[i],memory_order_relaxed);
    s.rendered_frames=atomic_load_explicit(&frames,memory_order_relaxed);
    s.invalid_callbacks=atomic_load_explicit(&bad,memory_order_relaxed);
    s.vorbis_bytes=atomic_load_explicit(&decoded,memory_order_relaxed);
    return s;
}
