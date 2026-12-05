#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#import "GraphicsProbe.h"
#include "RuntimeProbe.h"

@interface FO3ProbeView : UIView
@property(nonatomic,strong) FO3GraphicsProbe *graphics;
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
        char runtimeMessage[256];
        fo3_runtime_probe(runtimeMessage, sizeof runtimeMessage);
        self.runtimeStatus = [NSString stringWithUTF8String:runtimeMessage];
        self.status = [UILabel new];
        self.status.textColor = UIColor.whiteColor;
        self.status.textAlignment = NSTextAlignmentCenter;
        self.status.numberOfLines = 0;
        NSString *error = nil;
        self.graphics = [[FO3GraphicsProbe alloc] initWithDevice:metal.device error:&error];
        self.status.text = [NSString stringWithFormat:@"Fallout 3 iOS 0.3.0\n%@\n%@", self.runtimeStatus,
            self.graphics ? @"Metal pipeline ready" : (error ?: @"Graphics initialization failed")];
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
    if (!self.graphics || !self.window || self.bounds.size.width <= 0 || self.bounds.size.height <= 0) return;
    id<CAMetalDrawable> drawable = [metal nextDrawable];
    if (!drawable) return;
    __weak FO3ProbeView *weakSelf = self;
    [self.graphics renderDrawable:drawable completion:^(NSString *result) {
        weakSelf.status.text = [NSString stringWithFormat:@"Fallout 3 iOS 0.3.0\n%@\n%@\nSynthetic probe only", weakSelf.runtimeStatus, result];
    }];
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
