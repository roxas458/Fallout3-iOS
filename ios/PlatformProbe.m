#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#import "GraphicsProbe.h"
#import "GameData.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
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
        self.status.text = [NSString stringWithFormat:@"Fallout 3 iOS 0.4.0\n%@\n%@", self.runtimeStatus,
            self.graphics ? @"Metal pipeline ready" : (error ?: @"Graphics initialization failed")];
        [self addSubview:self.status];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    self.status.frame = CGRectInset(self.bounds, 24, 70);
    CGFloat scale = self.window.screen.scale ?: UIScreen.mainScreen.scale;
    CAMetalLayer *metal = (CAMetalLayer *)self.layer;
    metal.contentsScale = scale;
    metal.drawableSize = CGSizeMake(self.bounds.size.width * scale, self.bounds.size.height * scale);
    if (!self.graphics || !self.window || self.bounds.size.width <= 0 || self.bounds.size.height <= 0) return;
    id<CAMetalDrawable> drawable = [metal nextDrawable];
    if (!drawable) return;
    __weak FO3ProbeView *weakSelf = self;
    [self.graphics renderDrawable:drawable completion:^(NSString *result) {
        weakSelf.status.text = [NSString stringWithFormat:@"Fallout 3 iOS 0.4.0\n%@\n%@\nSynthetic probe only", weakSelf.runtimeStatus, result];
    }];
}
@end

@interface FO3DataController : UIViewController <UIDocumentPickerDelegate>
@property(nonatomic,strong) FO3GameData *gameData;
@property(nonatomic,strong) UIButton *importButton;
@property(nonatomic,strong) UILabel *dataStatus;
@end
@implementation FO3DataController
- (void)loadView { self.view = [[FO3ProbeView alloc] initWithFrame:UIScreen.mainScreen.bounds]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    NSError *error = nil;
    self.gameData = [[FO3GameData alloc] initWithError:&error];
    self.importButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.importButton setTitle:@"Import Fallout 3 folder" forState:UIControlStateNormal];
    self.importButton.backgroundColor = UIColor.systemBackgroundColor;
    self.importButton.layer.cornerRadius = 8;
    self.importButton.enabled = self.gameData != nil;
    [self.importButton addTarget:self action:@selector(pickFolder) forControlEvents:UIControlEventTouchUpInside];
    self.dataStatus = [UILabel new];
    self.dataStatus.textColor = UIColor.whiteColor;
    self.dataStatus.textAlignment = NSTextAlignmentCenter;
    self.dataStatus.numberOfLines = 2;
    self.dataStatus.font = [UIFont systemFontOfSize:13];
    self.dataStatus.text = self.gameData ? [self.gameData installationStatus] : error.localizedDescription;
    [self.view addSubview:self.importButton]; [self.view addSubview:self.dataStatus];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect safe = UIEdgeInsetsInsetRect(self.view.bounds,self.view.safeAreaInsets);
    self.importButton.frame = CGRectMake(CGRectGetMidX(safe)-125,CGRectGetMinY(safe)+4,250,42);
    self.dataStatus.frame = CGRectMake(CGRectGetMinX(safe)+8,CGRectGetMaxY(safe)-50,CGRectGetWidth(safe)-16,48);
}
- (void)pickFolder {
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeFolder] asCopy:NO];
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    [self presentViewController:picker animated:YES completion:nil];
}
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    (void)controller;
    NSURL *url = urls.firstObject;
    if (!url || !self.importButton.enabled) return;
    self.importButton.enabled = NO;
    self.dataStatus.text = @"Validating and copying local game files…";
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        @autoreleasepool {
            BOOL access = [url startAccessingSecurityScopedResource];
            __block NSString *result = nil;
            __block NSError *importError = nil;
            NSError *coordinationError = nil;
            NSFileCoordinator *coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
            [coordinator coordinateReadingItemAtURL:url options:0 error:&coordinationError byAccessor:^(NSURL *coordinated) {
                result = [self.gameData importFolder:coordinated error:&importError];
            }];
            if (access) [url stopAccessingSecurityScopedResource];
            NSString *status = result ?: [NSString stringWithFormat:@"Import failed: %@", (importError ?: coordinationError).localizedDescription ?: @"Invalid game folder"];
            dispatch_async(dispatch_get_main_queue(), ^{
                self.dataStatus.text = status;
                self.importButton.enabled = YES;
            });
        }
    });
}
@end

@interface FO3AppDelegate : UIResponder <UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation FO3AppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    UIViewController *controller = [FO3DataController new];
    self.window.rootViewController = controller;
    [self.window makeKeyAndVisible];
    return YES;
}
@end

int main(int argc, char **argv) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(FO3AppDelegate.class)); }
}
