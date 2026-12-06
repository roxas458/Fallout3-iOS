#import <AVFoundation/AVFoundation.h>
#import "FNVNativeMedia.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <TargetConditionals.h>
#if defined(FO3_IOS_NATIVE_HOST)
#include "AudioTelemetry.h"
#define AUDIO_EVENT(e) fo3_audio_event(e)
#else
#define AUDIO_EVENT(e) ((void)0)
#endif
void fnv_video_all_active(int active);
void fnv_dshow_all_active(int active);
static AVAudioEngine *audioEngine;
static AVAudioSourceNode *audioSource;
static BOOL mediaActive=YES;
#if TARGET_OS_IPHONE && defined(FO3_IOS_NATIVE_HOST)
static BOOL interrupted,requested;
static void observeAudio(void);
#endif
int fnv_audio_start(void){
#if defined(FO3_PUBLIC_HOST_FIXTURE)
    // Deterministic fixture mixes explicitly, never concurrently with an output callback.
    if(getenv("FO3_AUDIO_OFFLINE"))return 1;
#endif
    @synchronized(AVAudioEngine.class){
        NSError *error=nil;
#if TARGET_OS_IPHONE
#if defined(FO3_IOS_NATIVE_HOST)
        requested=YES;observeAudio();
        if(!mediaActive||interrupted)return 0;
#endif
        AVAudioSession *session=AVAudioSession.sharedInstance;
        if(![session setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeDefault options:0 error:&error] ||
           ![session setActive:YES error:&error]){
            AUDIO_EVENT(FO3_AUDIO_ERROR);fprintf(stderr,"[audio] session failed: %s\n",error.localizedDescription.UTF8String);return 0;
        }
#endif
        if(!audioEngine){
            audioEngine=[AVAudioEngine new];AVAudioFormat *format=[[AVAudioFormat alloc] initStandardFormatWithSampleRate:48000 channels:2];
            audioSource=[[AVAudioSourceNode alloc] initWithFormat:format renderBlock:^OSStatus(BOOL *silence,const AudioTimeStamp *time,AVAudioFrameCount count,AudioBufferList *data){
                (void)time;
                BOOL valid=data&&data->mNumberBuffers==2&&data->mBuffers[0].mData&&data->mBuffers[1].mData&&
                    data->mBuffers[0].mNumberChannels==1&&data->mBuffers[1].mNumberChannels==1&&
                    data->mBuffers[0].mDataByteSize>=(size_t)count*sizeof(float)&&data->mBuffers[1].mDataByteSize>=(size_t)count*sizeof(float);
                *silence=!valid;
                if(valid)fnv_audio_mix(data->mBuffers[0].mData,data->mBuffers[1].mData,count,48000);
                else if(data)for(unsigned i=0;i<data->mNumberBuffers;i++)if(data->mBuffers[i].mData)memset(data->mBuffers[i].mData,0,data->mBuffers[i].mDataByteSize);
#if defined(FO3_IOS_NATIVE_HOST)
                fo3_audio_frames(count,valid);
#endif
                return noErr;
            }];
            [audioEngine attachNode:audioSource];[audioEngine connect:audioSource to:audioEngine.mainMixerNode format:format];
        }
        if(!audioEngine.running && mediaActive){
            if(![audioEngine startAndReturnError:&error]){
                AUDIO_EVENT(FO3_AUDIO_ERROR);fprintf(stderr,"[audio] output failed: %s\n",error.localizedDescription.UTF8String);return 0;
            }
            AUDIO_EVENT(FO3_AUDIO_START);
        }
        return audioEngine.running;
    }
}
#if TARGET_OS_IPHONE && defined(FO3_IOS_NATIVE_HOST)
static void observeAudio(void){
    static dispatch_once_t once;
    dispatch_once(&once,^{
        NSNotificationCenter *nc=NSNotificationCenter.defaultCenter;
        [nc addObserverForName:AVAudioSessionInterruptionNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n){
            BOOL resume=NO,pause=NO;
            @synchronized(AVAudioEngine.class){
                if([n.userInfo[AVAudioSessionInterruptionTypeKey] unsignedIntegerValue]==AVAudioSessionInterruptionTypeBegan){
                    interrupted=YES;[audioEngine pause];AUDIO_EVENT(FO3_AUDIO_INTERRUPT);pause=YES;
                }else{
                    interrupted=NO;
                    resume=mediaActive&&requested&&([n.userInfo[AVAudioSessionInterruptionOptionKey] unsignedIntegerValue]&AVAudioSessionInterruptionOptionShouldResume);
                }
            }
            if(pause){fnv_video_all_active(0);fnv_dshow_all_active(0);}
            if(resume){fnv_audio_start();fnv_video_all_active(1);fnv_dshow_all_active(1);}
        }];
        [nc addObserverForName:AVAudioSessionMediaServicesWereResetNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n){
            (void)n;BOOL resume;
            @synchronized(AVAudioEngine.class){[audioEngine stop];audioEngine=nil;audioSource=nil;resume=mediaActive&&requested&&!interrupted;}
            AUDIO_EVENT(FO3_AUDIO_ERROR);if(resume)fnv_audio_start();
        }];
        [nc addObserverForName:AVAudioSessionRouteChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n){
            (void)n;AUDIO_EVENT(FO3_AUDIO_ROUTE);
        }];
    });
}
#endif
void fnv_media_active(int active){
    BOOL resume=NO;
    @synchronized(AVAudioEngine.class){
        mediaActive=!!active;
        if(!active)[audioEngine pause];
#if TARGET_OS_IPHONE && defined(FO3_IOS_NATIVE_HOST)
        if(!active&&requested)[AVAudioSession.sharedInstance setActive:NO withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:NULL];
        resume=mediaActive&&requested&&!interrupted;
        active=mediaActive&&!interrupted;
#else
        resume=mediaActive&&audioEngine!=nil;
#endif
    }
    if(resume)fnv_audio_start();
    fnv_video_all_active(active);
    fnv_dshow_all_active(active);
}
