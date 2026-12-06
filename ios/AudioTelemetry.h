#pragma once
#include <stdint.h>
enum {FO3_AUDIO_START,FO3_AUDIO_ERROR,FO3_AUDIO_INTERRUPT,FO3_AUDIO_ROUTE,FO3_VIDEO_OPEN,FO3_VIDEO_MISSING,FO3_VIDEO_DECODE,FO3_VIDEO_ERROR,FO3_VORBIS_OPEN,FO3_VORBIS_ERROR,FO3_AUDIO_EVENT_COUNT};
typedef struct {uint64_t events[FO3_AUDIO_EVENT_COUNT],rendered_frames,invalid_callbacks,vorbis_bytes;} FO3AudioStats;
void fo3_audio_event(unsigned event);
void fo3_audio_frames(uint64_t frames,int valid);
void fo3_audio_vorbis_bytes(uint64_t bytes);
FO3AudioStats fo3_audio_stats(void);
