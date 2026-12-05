#import "MediaProbe.h"
#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
#include "FNVNativeMedia.h"
#include <math.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>

static _Atomic unsigned long long renderedFrames;
static const unsigned sampleRate = 48000;

@interface FO3MediaProbe ()
@property(nonatomic,strong) AVAudioEngine *engine;
@property(nonatomic,strong) AVAudioSourceNode *source;
@property(nonatomic,strong) NSMutableArray *observers;
@property(nonatomic,assign) uint32_t voice;
@property(nonatomic,assign) NSUInteger generation;
@end

@implementation FO3MediaProbe
- (instancetype)init {
    if (!(self = [super init])) return nil;
    self.observers = [NSMutableArray array];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    __weak FO3MediaProbe *weakSelf = self;
    for (NSString *name in @[AVAudioSessionInterruptionNotification,
                             AVAudioSessionMediaServicesWereResetNotification,
                             AVAudioSessionRouteChangeNotification,
                             UIApplicationWillResignActiveNotification]) {
        id token = [nc addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *note) {
                FO3MediaProbe *s = weakSelf;
                if (!s || !s.voice) return;
                if ([note.name isEqualToString:AVAudioSessionInterruptionNotification] &&
                    [note.userInfo[AVAudioSessionInterruptionTypeKey] unsignedIntegerValue] != AVAudioSessionInterruptionTypeBegan) return;
                if ([note.name isEqualToString:AVAudioSessionRouteChangeNotification] &&
                    [note.userInfo[AVAudioSessionRouteChangeReasonKey] unsignedIntegerValue] != AVAudioSessionRouteChangeReasonOldDeviceUnavailable) return;
                [s stop];
                [s report:@"Audio stopped after interruption or route change; tap Audio to retry"];
            }];
        [self.observers addObject:token];
    }
    return self;
}
- (void)report:(NSString *)message { if (self.statusHandler) self.statusHandler(message); }
- (NSString *)runMixerChecks {
    if (self.voice) return @"Stop playback before testing the mixer";
    const int16_t mono[] = {8192,8192,8192,8192};
    float left[4], right[4];
    uint32_t v = fnv_audio_voice_create(sizeof mono,1,sampleRate,16,1);
    if (!v) return @"PCM fixture allocation failed";
    unsigned passed = 0;
    fnv_audio_voice_write(v,0,mono,sizeof mono);
    fnv_audio_voice_play(v,0);
    fnv_audio_mix(left,right,4,sampleRate);
    if (fabsf(left[0]-0.25f)<0.001f && fabsf(right[0]-0.25f)<0.001f) ++passed;
    int playing=1, loop=1;
    fnv_audio_voice_cursor(v,&playing,&loop);
    if (!playing && !loop) ++passed;

    fnv_audio_voice_seek(v,0);
    fnv_audio_voice_set_3d_enable(v,1);
    fnv_audio_voice_set_3d_distances(v,1,100);
    fnv_audio_voice_set_3d_pos(v,1,0,0);
    fnv_audio_voice_play(v,1);
    fnv_audio_mix(left,right,4,sampleRate);
    if (right[0]>left[0] && left[0]>=0) ++passed;
    fnv_audio_voice_set_3d_pos(v,101,0,0);
    fnv_audio_mix(left,right,4,sampleRate);
    if (fabsf(left[0])<0.0001f && fabsf(right[0])<0.0001f) ++passed;

    fnv_audio_voice_stop(v);
    fnv_audio_voice_destroy(v);
    return [NSString stringWithFormat:@"PCM mixer checks: %u/4",passed];
}
- (void)stop {
    ++self.generation;
    BOOL ownedSession = self.engine != nil;
    [self.engine stop];
    self.source = nil;
    self.engine = nil;
    if (self.voice) {
        fnv_audio_voice_stop(self.voice);
        fnv_audio_voice_destroy(self.voice);
        self.voice=0;
    }
    if (ownedSession) [AVAudioSession.sharedInstance setActive:NO
        withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:NULL];
}
- (void)playTest {
    [self stop];
    NSString *checks = [self runMixerChecks];
    if (![checks isEqualToString:@"PCM mixer checks: 4/4"]) { [self report:checks]; return; }

    NSError *error = nil;
    AVAudioSession *session = AVAudioSession.sharedInstance;
    if (![session setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeDefault
                      options:AVAudioSessionCategoryOptionMixWithOthers error:&error] ||
        ![session setActive:YES error:&error]) {
        [self report:error.localizedDescription ?: @"Audio session failed"]; return;
    }
    self.engine = [AVAudioEngine new];
    AVAudioFormat *format = [[AVAudioFormat alloc] initStandardFormatWithSampleRate:sampleRate channels:2];
    atomic_store_explicit(&renderedFrames,0,memory_order_relaxed);
    self.source = [[AVAudioSourceNode alloc] initWithFormat:format
        renderBlock:^OSStatus(BOOL *silence,const AudioTimeStamp *time,AVAudioFrameCount frames,AudioBufferList *data) {
            (void)time;
            if (data->mNumberBuffers==2 && data->mBuffers[0].mData && data->mBuffers[1].mData &&
                data->mBuffers[0].mNumberChannels==1 && data->mBuffers[1].mNumberChannels==1 &&
                data->mBuffers[0].mDataByteSize>=frames*sizeof(float) &&
                data->mBuffers[1].mDataByteSize>=frames*sizeof(float)) {
                fnv_audio_mix(data->mBuffers[0].mData,data->mBuffers[1].mData,frames,sampleRate);
                atomic_fetch_add_explicit(&renderedFrames,frames,memory_order_relaxed);
                *silence=NO;
            } else {
                for (UInt32 i=0;i<data->mNumberBuffers;++i)
                    if (data->mBuffers[i].mData) memset(data->mBuffers[i].mData,0,data->mBuffers[i].mDataByteSize);
                *silence=YES;
            }
            return noErr;
        }];
    if (!self.source || !format) { [self stop]; [self report:@"Audio graph allocation failed"]; return; }
    [self.engine attachNode:self.source];
    [self.engine connect:self.source to:self.engine.mainMixerNode format:format];

    // Quiet, original diagnostic tone with a short fade at both ends.
    const unsigned frames=sampleRate/2;
    int16_t *samples=calloc(frames,sizeof *samples);
    self.voice=fnv_audio_voice_create(frames*sizeof *samples,1,sampleRate,16,1);
    if (!samples || !self.voice) {
        free(samples); [self stop]; [self report:@"Tone allocation failed"]; return;
    }
    for (unsigned i=0;i<frames;++i) {
        double fade=fmin(1.0,fmin(i/480.0,(frames-1-i)/480.0));
        samples[i]=(int16_t)(1800.0*fade*sin(2.0*3.141592653589793*440.0*i/sampleRate));
    }
    fnv_audio_voice_write(self.voice,0,samples,frames*sizeof *samples);
    free(samples);
    fnv_audio_voice_play(self.voice,0);
    [self.engine prepare];
    if (![self.engine startAndReturnError:&error]) {
        [self stop]; [self report:error.localizedDescription ?: @"Audio engine start failed"]; return;
    }
    [self report:@"PCM 4/4; playing 0.5-second diagnostic tone"];
    NSUInteger token=self.generation;
    __weak FO3MediaProbe *weakSelf=self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(1.2*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        FO3MediaProbe *s=weakSelf;
        if (!s || s.generation!=token) return;
        unsigned long long count=atomic_load_explicit(&renderedFrames,memory_order_relaxed);
        int playing=1,loop=0;
        fnv_audio_voice_cursor(s.voice,&playing,&loop);
        [s stop];
        [s report:count>=frames && !playing ? @"PCM 4/4; native audio render completed" : @"Audio callback or voice completion not confirmed"];
    });
}
- (void)dealloc {
    for (id token in self.observers) [NSNotificationCenter.defaultCenter removeObserver:token];
    [self.engine stop];
    if (self.voice) { fnv_audio_voice_stop(self.voice); fnv_audio_voice_destroy(self.voice); }
}
@end
