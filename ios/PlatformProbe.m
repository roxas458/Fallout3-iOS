#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#import "GraphicsProbe.h"
#import "GameData.h"
#import "MediaProbe.h"
#import "TouchController.h"
#import "LaunchPreflight.h"
#import <AVKit/AVKit.h>
#import <AVFoundation/AVFoundation.h>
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
        self.status.text = [NSString stringWithFormat:@"Fallout 3 iOS 0.7.0\n%@\n%@", self.runtimeStatus,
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
        weakSelf.status.text = [NSString stringWithFormat:@"Fallout 3 iOS 0.7.0\n%@\n%@\nSynthetic probe only", weakSelf.runtimeStatus, result];
    }];
}
@end

@interface FO3DataController : UIViewController <UIDocumentPickerDelegate>
@property(nonatomic,strong) FO3GameData *gameData;
@property(nonatomic,strong) UIButton *importButton;
@property(nonatomic,strong) UILabel *dataStatus;
@property(nonatomic,strong) FO3MediaProbe *media;
@property(nonatomic,strong) UIButton *audioButton;
@property(nonatomic,strong) UIButton *videoButton;
@property(nonatomic,strong) UIButton *controlsButton;
@property(nonatomic,strong) UIButton *preflightButton;
@property(nonatomic,strong) UILabel *mediaStatus;
@property(nonatomic,assign) BOOL pickingVideo;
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
    self.media = [FO3MediaProbe new];
    self.mediaStatus = [UILabel new];
    self.mediaStatus.textColor = UIColor.whiteColor;
    self.mediaStatus.textAlignment = NSTextAlignmentCenter;
    self.mediaStatus.font = [UIFont systemFontOfSize:12];
    self.mediaStatus.numberOfLines = 2;
    self.mediaStatus.text = @"Audio / video diagnostics";
    __weak FO3DataController *weakSelf=self;
    self.media.statusHandler = ^(NSString *status){ weakSelf.mediaStatus.text=status; };
    self.audioButton=[self mediaButton:@"Audio" action:@selector(testAudio)];
    self.videoButton=[self mediaButton:@"Video" action:@selector(pickVideo)];
    self.controlsButton=[self mediaButton:@"Controls" action:@selector(openControls)];
    self.preflightButton=[self mediaButton:@"Boot check" action:@selector(checkBoot)];
    [self.view addSubview:self.mediaStatus];
}
- (UIButton *)mediaButton:(NSString *)title action:(SEL)action {
    UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.backgroundColor=UIColor.systemBackgroundColor;
    b.layer.cornerRadius=8;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:b];
    return b;
}
- (void)checkBoot {
    if(!self.gameData||!self.importButton.enabled)return;
    [self.media stop];
    self.preflightButton.enabled=NO;
    self.importButton.enabled=NO;
    NSDictionary *environment=[self.gameData runtimeEnvironment];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        @autoreleasepool {
            NSString *result=FO3LaunchPreflight(environment);
            dispatch_async(dispatch_get_main_queue(),^{
                self.importButton.enabled=YES;self.preflightButton.enabled=YES;
                UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"Fallout 3 boot preflight" message:result preferredStyle:UIAlertControllerStyleAlert];
                [alert addAction:[UIAlertAction actionWithTitle:@"Close" style:UIAlertActionStyleCancel handler:nil]];
                if(!self.presentedViewController)[self presentViewController:alert animated:YES completion:nil];
                else self.mediaStatus.text=result;
            });
        }
    });
}
- (void)openControls {
    [self.media stop];
    FO3TouchController *controller=[FO3TouchController new];
    controller.modalPresentationStyle=UIModalPresentationFullScreen;
    [self presentViewController:controller animated:YES completion:nil];
}
- (void)testAudio { [self.media playTest]; }
- (void)pickVideo {
    [self.media stop];
    self.pickingVideo=YES;
    UIDocumentPickerViewController *picker=[[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:@[UTTypeMPEG4Movie,UTTypeQuickTimeMovie] asCopy:YES];
    picker.delegate=self;
    picker.allowsMultipleSelection=NO;
    [self presentViewController:picker animated:YES completion:nil];
}
- (void)openVideo:(NSURL *)url {
    if (!url) return;
    self.videoButton.enabled=NO;
    self.mediaStatus.text=@"Checking local video…";
    AVURLAsset *asset=[AVURLAsset URLAssetWithURL:url options:nil];
    [asset loadValuesAsynchronouslyForKeys:@[@"playable",@"tracks"] completionHandler:^{
        NSError *error=nil;
        BOOL ready=[asset statusOfValueForKey:@"playable" error:&error]==AVKeyValueStatusLoaded &&
            [asset statusOfValueForKey:@"tracks" error:&error]==AVKeyValueStatusLoaded &&
            asset.playable && [asset tracksWithMediaType:AVMediaTypeVideo].count>0;
        dispatch_async(dispatch_get_main_queue(),^{
            self.videoButton.enabled=YES;
            if (!ready) {
                self.mediaStatus.text=error.localizedDescription ?: @"Unsupported video or no video track";
                return;
            }
            if (self.presentedViewController || UIApplication.sharedApplication.applicationState!=UIApplicationStateActive) {
                self.mediaStatus.text=@"Video ready; reopen when app is active";
                return;
            }
            [self.media stop];
            AVPlayerViewController *player=[AVPlayerViewController new];
            player.player=[AVPlayer playerWithPlayerItem:[AVPlayerItem playerItemWithAsset:asset]];
            player.modalPresentationStyle=UIModalPresentationFullScreen;
            self.mediaStatus.text=@"Local video opened; playback requires device validation";
            [self presentViewController:player animated:YES completion:^{ [player.player play]; }];
        });
    }];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect safe = UIEdgeInsetsInsetRect(self.view.bounds,self.view.safeAreaInsets);
    CGFloat width=(CGRectGetWidth(safe)-30)/5;
    NSArray *buttons=@[self.importButton,self.audioButton,self.videoButton,self.controlsButton,self.preflightButton];
    for(NSUInteger i=0;i<buttons.count;i++) ((UIButton *)buttons[i]).frame=CGRectMake(CGRectGetMinX(safe)+5+i*(width+5),CGRectGetMinY(safe)+4,width,40);
    [self.importButton setTitle:@"Import game" forState:UIControlStateNormal];
    self.mediaStatus.frame=CGRectMake(CGRectGetMinX(safe)+8,CGRectGetMaxY(safe)-80,CGRectGetWidth(safe)-16,30);
    self.dataStatus.frame = CGRectMake(CGRectGetMinX(safe)+8,CGRectGetMaxY(safe)-50,CGRectGetWidth(safe)-16,48);
}
- (void)pickFolder {
    [self.media stop];
    self.pickingVideo=NO;
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeFolder] asCopy:NO];
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    [self presentViewController:picker animated:YES completion:nil];
}
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    (void)controller;
    NSURL *url = urls.firstObject;
    if (self.pickingVideo) { self.pickingVideo=NO; [self openVideo:url]; return; }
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
