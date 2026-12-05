#pragma once
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>

// Synthetic D3D9 shader fixture; not a full IDirect3DDevice9 implementation.
@interface FO3GraphicsProbe : NSObject
- (instancetype)initWithDevice:(id<MTLDevice>)device error:(NSString **)error;
- (void)renderDrawable:(id<CAMetalDrawable>)drawable completion:(void (^)(NSString *status))completion;
@end
