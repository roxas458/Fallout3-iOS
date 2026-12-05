#pragma once
#import <Foundation/Foundation.h>

@interface FO3MediaProbe : NSObject
// UI/main-thread ownership; render callback only calls the native PCM mixer.
@property(nonatomic,copy) void (^statusHandler)(NSString *);
- (NSString *)runMixerChecks;
- (void)playTest;
- (void)stop;
@end
