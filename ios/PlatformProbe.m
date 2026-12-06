#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#import "GraphicsProbe.h"
#import "GameData.h"
#import "MediaProbe.h"
#import "TouchController.h"
#import "LaunchPreflight.h"
#import "Performance.h"
#import "DeviceReport.h"
#import <AVKit/AVKit.h>
#import <AVFoundation/AVFoundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include "RuntimeProbe.h"
#include <math.h>

@interface FO3ProbeView : UIView
@property(nonatomic,strong) FO3GraphicsProbe *graphics;
@property(nonatomic,strong) UILabel *status;
@property(nonatomic,copy) NSString *runtimeStatus;
@property(nonatomic,assign) BOOL runtimePassed;
@property(nonatomic,strong) FO3Performance *performance;
@property(nonatomic,assign) double renderScale;
@property(nonatomic,assign) CGSize lastDrawableSize;
@property(nonatomic,assign) BOOL framePending;
- (void)invalidateFrame;
@end

@implementation FO3ProbeView
+ (Class)layerClass { return [CAMetalLayer class]; }
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        CAMetalLayer *metal = (CAMetalLayer *)self.layer;
        metal.device = MTLCreateSystemDefaultDevice();
        metal.pixelFormat = MTLPixelFormatBGRA8Unorm;
        metal.framebufferOnly = YES;
        self.performance=[FO3Performance new];
        self.renderScale=0.75;
        char runtimeMessage[256];
        CFTimeInterval runtimeStart=CACurrentMediaTime();
        self.runtimePassed=fo3_runtime_probe(runtimeMessage, sizeof runtimeMessage)!=0;
        self.performance.runtimeMs=(CACurrentMediaTime()-runtimeStart)*1000.0;
        self.runtimeStatus = [NSString stringWithUTF8String:runtimeMessage];
        self.status = [UILabel new];
        self.status.textColor = UIColor.whiteColor;
        self.status.textAlignment = NSTextAlignmentCenter;
        self.status.numberOfLines = 0;
        NSString *error = nil;
        CFTimeInterval graphicsStart=CACurrentMediaTime();
        self.graphics = [[FO3GraphicsProbe alloc] initWithDevice:metal.device error:&error];
        self.performance.graphicsInitMs=(CACurrentMediaTime()-graphicsStart)*1000.0;
        self.performance.graphicsResult=self.graphics?@"pipeline ready":(error?:@"failed");
        self.status.text = [NSString stringWithFormat:@"Fallout 3 iOS 0.9.2\n%@\n%@", self.runtimeStatus,
            self.graphics ? @"Metal pipeline ready" : (error ?: @"Graphics initialization failed")];
        [self addSubview:self.status];
    }
    return self;
}
- (void)invalidateFrame {self.lastDrawableSize=CGSizeZero;[self setNeedsLayout];}
- (void)didMoveToWindow { [super didMoveToWindow]; [self invalidateFrame]; }
- (void)layoutSubviews {
    [super layoutSubviews];
    self.status.frame = CGRectInset(self.bounds, 24, 70);
    CGFloat scale = self.window.screen.scale ?: UIScreen.mainScreen.scale;
    CAMetalLayer *metal = (CAMetalLayer *)self.layer;
    metal.contentsScale = scale;
    if (!self.graphics || !self.window || self.bounds.size.width <= 0 || self.bounds.size.height <= 0 ||
        self.framePending || UIApplication.sharedApplication.applicationState==UIApplicationStateBackground) return;
    CGSize size=CGSizeMake(MAX(1,round(self.bounds.size.width*scale*self.renderScale)),MAX(1,round(self.bounds.size.height*scale*self.renderScale)));
    if(CGSizeEqualToSize(size,self.lastDrawableSize)) return;
    metal.drawableSize=size;
    id<CAMetalDrawable> drawable = [metal nextDrawable];
    if (!drawable) return;
    self.framePending=YES;
    self.lastDrawableSize=size;
    CFTimeInterval start=CACurrentMediaTime();
    __weak FO3ProbeView *weakSelf = self;
    [self.graphics renderDrawable:drawable completion:^(NSString *result) {
        FO3ProbeView *view=weakSelf;
        view.framePending=NO;
        view.performance.lastFrameMs=(CACurrentMediaTime()-start)*1000.0;
        view.performance.graphicsResult=result;
        if([result hasSuffix:@"passed"])view.performance.completedFrames++;
        if(![result hasSuffix:@"passed"]) view.lastDrawableSize=CGSizeZero;
        view.status.text = [NSString stringWithFormat:@"Fallout 3 iOS 0.9.2\n%@\n%@\nSynthetic probe only", weakSelf.runtimeStatus, result];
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
@property(nonatomic,strong) UIButton *performanceButton;
@property(nonatomic,strong) UIButton *reportButton;
@property(nonatomic,copy) NSString *audioResult;
@property(nonatomic,copy) NSDictionary *touchResult;
@property(nonatomic,copy) NSString *bootResult;
@property(nonatomic,copy) NSString *videoResult;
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
    self.media.statusHandler = ^(NSString *status){ weakSelf.mediaStatus.text=status; weakSelf.audioResult=status; };
    self.audioButton=[self mediaButton:@"Audio" action:@selector(testAudio)];
    self.videoButton=[self mediaButton:@"Video" action:@selector(pickVideo)];
    self.controlsButton=[self mediaButton:@"Controls" action:@selector(openControls)];
    self.preflightButton=[self mediaButton:@"Boot check" action:@selector(checkBoot)];
    self.performanceButton=[self mediaButton:@"Metrics" action:@selector(showPerformance)];
    self.reportButton=[self mediaButton:@"Report" action:@selector(exportReport)];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(becameActive:) name:UIApplicationDidBecomeActiveNotification object:nil];
    [self.view addSubview:self.mediaStatus];
}
- (void)becameActive:(NSNotification *)note {
    (void)note;
    if(self.view.window && !self.presentedViewController) [(FO3ProbeView *)self.view invalidateFrame];
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)exportReport {
    if(!self.importButton.enabled && self.gameData) {
        self.mediaStatus.text=@"Finish the import or boot check before exporting";return;
    }
    FO3ProbeView *v=(FO3ProbeView *)self.view;
    id<MTLDevice> device=((CAMetalLayer *)v.layer).device;
    NSDictionary *env=self.gameData?[self.gameData runtimeEnvironment]:@{};
    NSString *audio=self.audioResult?:@"not tested";
    // A render callback is not confirmation that the tester heard the tone.
    NSDictionary *report=@{
        @"schema":@1,@"version":@"0.9.2",@"timestamp":[[NSISO8601DateFormatter new] stringFromDate:NSDate.date],
        @"syntheticOnly":@YES,@"gameExecuted":@NO,
        @"runtime":@{@"passed":@(v.runtimePassed),@"detail":v.runtimeStatus?:@"not tested"},
        @"graphics":@{@"passed":@(v.performance.completedFrames>0),@"detail":v.performance.graphicsResult?:@"not tested",
            @"successfulReadbacks":@(v.performance.completedFrames),@"pending":@(v.framePending)},
        @"audio":@{@"lastEvent":audio,@"audibility":@"requires tester confirmation"},
        @"video":@{@"lastEvent":self.videoResult?:@"not tested",@"actualPlayback":@"requires tester confirmation"},
        @"input":self.touchResult?:@{@"status":@"not tested"},
        @"importStatus":self.gameData?[self.gameData installationStatus]:@"storage unavailable",
        @"bootPreflight":self.bootResult?:@"not tested",
        @"saveDirectoryRoundTrip":FO3StorageCheck(env[@"FNV_SAVES_DIR"]),
        @"metrics":[v.performance reportForDevice:device.name scale:v.renderScale metalBytes:device.currentAllocatedSize]
    };
    NSError *error=nil;
    NSURL *url=FO3ExportDeviceReport(report,&error);
    if(!url){self.mediaStatus.text=error.localizedDescription?:@"Report export failed";return;}
    UIActivityViewController *share=[[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    share.popoverPresentationController.sourceView=self.reportButton;
    share.popoverPresentationController.sourceRect=self.reportButton.bounds;
    share.completionWithItemsHandler=^(UIActivityType type,BOOL completed,NSArray *items,NSError *activityError){
        (void)type;(void)completed;(void)items;(void)activityError;
        [NSFileManager.defaultManager removeItemAtURL:url error:NULL];
    };
    [self presentViewController:share animated:YES completion:nil];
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
- (void)didReceiveMemoryWarning {
    [super didReceiveMemoryWarning];
    ((FO3ProbeView *)self.view).performance.memoryWarnings++;
    [self.media stop];
}
- (void)showPerformance {
    FO3ProbeView *v=(FO3ProbeView *)self.view;
    id<MTLDevice> device=((CAMetalLayer *)v.layer).device;
    NSString *summary=[v.performance summaryForDevice:device.name scale:v.renderScale metalBytes:device.currentAllocatedSize];
    if(self.gameData && self.importButton.enabled){
        NSString *root=[self.gameData runtimeEnvironment][@"FNV_ROOT"];
        NSURL *url=[NSURL fileURLWithPath:[[root stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"Logs/Performance.plist"]];
        NSError *error=nil;
        BOOL saved=[[v.performance reportForDevice:device.name scale:v.renderScale metalBytes:device.currentAllocatedSize] writeToURL:url error:&error];
        summary=[summary stringByAppendingString:saved?@"\nReport saved":@"\nReport could not be saved"];
    }
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"Performance probe" message:summary preferredStyle:UIAlertControllerStyleAlert];
    for(NSNumber *value in @[@0.5,@0.75,@1.0]){
        [alert addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"Render scale %.0f%%",value.doubleValue*100] style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){
            (void)action;v.renderScale=value.doubleValue;[v invalidateFrame];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"Close" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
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
                self.bootResult=result;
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
    __weak FO3DataController *weakSelf=self;
    controller.reportHandler=^(NSDictionary *result){weakSelf.touchResult=result;};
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
    self.videoResult=@"validation pending";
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
                self.videoResult=@"asset rejected";
                return;
            }
            if (self.presentedViewController || UIApplication.sharedApplication.applicationState!=UIApplicationStateActive) {
                self.mediaStatus.text=@"Video ready; reopen when app is active";
                self.videoResult=@"playable asset; presentation deferred";
                return;
            }
            [self.media stop];
            AVPlayerViewController *player=[AVPlayerViewController new];
            player.player=[AVPlayer playerWithPlayerItem:[AVPlayerItem playerItemWithAsset:asset]];
            player.modalPresentationStyle=UIModalPresentationFullScreen;
            self.mediaStatus.text=@"Local video opened; playback requires device validation";
            self.videoResult=@"playable video track; native player presented";
            [self presentViewController:player animated:YES completion:^{ [player.player play]; }];
        });
    }];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect safe = UIEdgeInsetsInsetRect(self.view.bounds,self.view.safeAreaInsets);
    CGFloat width=(CGRectGetWidth(safe)-40)/7;
    NSArray *buttons=@[self.importButton,self.audioButton,self.videoButton,self.controlsButton,self.preflightButton,self.performanceButton,self.reportButton];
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
                self.bootResult=nil;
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
