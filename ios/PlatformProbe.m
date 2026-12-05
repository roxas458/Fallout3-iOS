#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#include "RuntimeProbe.h"

@interface FO3ProbeView : UIView
@property(nonatomic,strong) id<MTLCommandQueue> queue;
@property(nonatomic,strong) UILabel *status;
@property(nonatomic,copy) NSString *runtimeStatus;
@end

@implementation FO3ProbeView
+ (Class)layerClass { return [CAMetalLayer class]; }
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        CAMetalLayer *metal = (CAMetalLayer *)self.layer;
        metal.device = MTLCreateSystemDefaultDevice();
        metal.pixelFormat = MTLPixelFormatBGRA8Unorm;
        metal.framebufferOnly = YES;
        self.queue = [metal.device newCommandQueue];
        char runtimeMessage[256];
        fo3_runtime_probe(runtimeMessage, sizeof runtimeMessage);
        self.runtimeStatus = [NSString stringWithUTF8String:runtimeMessage];
        self.status = [UILabel new];
        self.status.textColor = UIColor.whiteColor;
        self.status.textAlignment = NSTextAlignmentCenter;
        self.status.numberOfLines = 0;
        self.status.text = self.queue ? @"Fallout 3 iOS 0.2.0\nMetal device ready — testing surface" : @"Metal unavailable";
        [self addSubview:self.status];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    self.status.frame = CGRectInset(self.bounds, 20, 20);
    CGFloat scale = self.window.screen.scale ?: UIScreen.mainScreen.scale;
    CAMetalLayer *metal = (CAMetalLayer *)self.layer;
    metal.contentsScale = scale;
    metal.drawableSize = CGSizeMake(self.bounds.size.width * scale, self.bounds.size.height * scale);
    if (!self.queue || !self.window || self.bounds.size.width <= 0 || self.bounds.size.height <= 0) return;
    id<CAMetalDrawable> drawable = [metal nextDrawable];
    if (!drawable) { self.status.text = @"Metal drawable unavailable"; return; }
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = drawable.texture;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0.06, 0.12, 0.08, 1.0);
    id<MTLCommandBuffer> buffer = [self.queue commandBuffer];
    id<MTLRenderCommandEncoder> encoder = [buffer renderCommandEncoderWithDescriptor:pass];
    if (!buffer || !encoder) { self.status.text = @"Metal command creation failed"; return; }
    [encoder endEncoding];
    [buffer presentDrawable:drawable];
    __weak FO3ProbeView *weakSelf = self;
    [buffer addCompletedHandler:^(id<MTLCommandBuffer> completed) {
        BOOL success = completed.status == MTLCommandBufferStatusCompleted;
        dispatch_async(dispatch_get_main_queue(), ^{
            weakSelf.status.text = success ? [NSString stringWithFormat:@"Fallout 3 iOS 0.2.0\nMetal clear pass completed\n%@\nPlatform probe only", weakSelf.runtimeStatus] : [NSString stringWithFormat:@"Metal clear pass failed\n%@", weakSelf.runtimeStatus];
        });
    }];
    [buffer commit];
}
@end

@interface FO3AppDelegate : UIResponder <UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation FO3AppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    UIViewController *controller = [UIViewController new];
    controller.view = [[FO3ProbeView alloc] initWithFrame:self.window.bounds];
    self.window.rootViewController = controller;
    [self.window makeKeyAndVisible];
    return YES;
}
@end

int main(int argc, char **argv) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(FO3AppDelegate.class)); }
}
