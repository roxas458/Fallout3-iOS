#pragma once
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
@interface FO3NativePerformance : NSObject
@property(nonatomic,readonly) NSUInteger memoryWarnings;
- (void)updatePressure;
- (void)memoryWarning;
- (NSDictionary *)sampleWithDevice:(id<MTLDevice>)device requestedFPS:(unsigned)fps;
@end
