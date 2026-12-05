#pragma once
#import <Foundation/Foundation.h>
// Main thread owns the report and timing fields.
@interface FO3Performance : NSObject
@property(nonatomic,assign) double runtimeMs;
@property(nonatomic,assign) double graphicsInitMs;
@property(nonatomic,assign) double lastFrameMs;
@property(nonatomic,assign) NSUInteger completedFrames;
@property(nonatomic,assign) NSUInteger memoryWarnings;
@property(nonatomic,copy) NSString *graphicsResult;
- (NSString *)summaryForDevice:(NSString *)device scale:(double)scale metalBytes:(uint64_t)metalBytes;
- (NSDictionary *)reportForDevice:(NSString *)device scale:(double)scale metalBytes:(uint64_t)metalBytes;
@end
