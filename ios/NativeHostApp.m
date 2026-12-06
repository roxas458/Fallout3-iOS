#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <CommonCrypto/CommonDigest.h>
#import "NativeSurface.h"
#import "GameplayOverlay.h"
#import "GameData.h"
#import "GameEnvironment.h"
#import "FNVNativeMedia.h"
#include "FNVDisplay.h"
#include "PEImage.h"
#include "BootAudit.h"
#include "RenderTelemetry.h"
#include "AudioTelemetry.h"
#include "host.h"
#include <stdlib.h>
#include <unistd.h>
#ifdef FO3_PRIVATE_AOT
#include "AOTIdentity.h"
#else
#include "HostFixture.h"
#include "RenderFixture.h"
#include "InputFixture.h"
#include "AudioFixture.h"
#endif
extern int fnv_run_game(int argc,char **argv);
extern int rt_has_fn(uint32_t address);
static NSURL *bootJournal(void){
    NSURL *base=[NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    if(!base)return nil;
    NSURL *folder=[base URLByAppendingPathComponent:@"FO3BootLogs" isDirectory:YES];
    if(![NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:NULL])return nil;
    return [folder URLByAppendingPathComponent:@"LastBoot.plist"];
}
void fo3_native_host_stage(const char *stage,uint32_t value){
    @autoreleasepool {
        NSURL *url=bootJournal();if(!url)return;
        NSDictionary *r=@{@"version":@"0.15.0",@"stage":[NSString stringWithUTF8String:stage],@"value":@(value),@"time":NSDate.date};
        [r writeToURL:url error:NULL];
    }
}


@interface FO3NativeView : UIView
@end
@implementation FO3NativeView
+ (Class)layerClass{return CAMetalLayer.class;}
@end
@interface FO3NativeController : UIViewController<UIDocumentPickerDelegate>
@property(nonatomic,strong) FO3NativeView *surfaceView;
@property(nonatomic,strong) UILabel *status;
@property(nonatomic,strong) UIButton *start;
@property(nonatomic,strong) UIButton *importButton;
@property(nonatomic,strong) UIButton *reportButton;
@property(nonatomic,copy) NSDictionary *auditResult;
@property(nonatomic,copy) NSDictionary *environmentResult;
@property(nonatomic,strong) FO3GameData *gameData;
@property(nonatomic,assign) BOOL started;
@property(nonatomic,assign) BOOL guestRunning;
@property(nonatomic,strong) FO3GameplayOverlay *controls;
@end
@implementation FO3NativeController
- (void)viewDidLoad{
    [super viewDidLoad];self.view.backgroundColor=UIColor.blackColor;
    self.surfaceView=[FO3NativeView new];[self.view addSubview:self.surfaceView];
    fo3_install_surface((CAMetalLayer *)self.surfaceView.layer);
    self.controls=[[FO3GameplayOverlay alloc] initWithFrame:CGRectZero];[self.view addSubview:self.controls];
    self.status=[UILabel new];self.status.textColor=UIColor.whiteColor;self.status.numberOfLines=0;self.status.textAlignment=NSTextAlignmentCenter;
    self.start=[UIButton buttonWithType:UIButtonTypeSystem];[self.start addTarget:self action:@selector(startHost) forControlEvents:UIControlEventTouchUpInside];
#ifdef FO3_PRIVATE_AOT
    NSError *error=nil;self.gameData=[[FO3GameData alloc] initWithError:&error];
    self.status.text=self.gameData?[self.gameData installationStatus]:error.localizedDescription;
    self.importButton=[UIButton buttonWithType:UIButtonTypeSystem];[self.importButton setTitle:@"Import Fallout 3 folder" forState:UIControlStateNormal];
    [self.importButton addTarget:self action:@selector(importFolder) forControlEvents:UIControlEventTouchUpInside];[self.view addSubview:self.importButton];
    self.importButton.enabled=self.gameData!=nil;self.start.enabled=self.gameData!=nil;
    [self.start setTitle:@"Experimental game boot (once)" forState:UIControlStateNormal];
#else
    self.status.text=@"Native host 0.15.0 — original synthetic PE and Win32 import test only. No game code.";
    [self.start setTitle:@"Run native host fixture" forState:UIControlStateNormal];
#endif
    NSDictionary *last=[NSDictionary dictionaryWithContentsOfURL:bootJournal()];
    if(last[@"stage"])self.status.text=[self.status.text stringByAppendingFormat:@"\nPrevious boot stage: %@",last[@"stage"]];
    self.reportButton=[UIButton buttonWithType:UIButtonTypeSystem];[self.reportButton setTitle:@"Boot report" forState:UIControlStateNormal];
    [self.reportButton addTarget:self action:@selector(showBootReport) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.reportButton];
    [self.view addSubview:self.status];[self.view addSubview:self.start];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(inactive:) name:UIApplicationWillResignActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(active:) name:UIApplicationDidBecomeActiveNotification object:nil];
}
- (void)viewDidLayoutSubviews{
    [super viewDidLayoutSubviews];self.surfaceView.frame=self.view.bounds;
    CGRect r=UIEdgeInsetsInsetRect(self.view.bounds,self.view.safeAreaInsets);
    self.controls.frame=CGRectMake(CGRectGetMinX(r),CGRectGetMinY(r)+36,CGRectGetWidth(r),MAX(1,CGRectGetHeight(r)-36));
    self.status.frame=CGRectMake(CGRectGetMinX(r)+12,CGRectGetMinY(r)+8,CGRectGetWidth(r)-24,64);
    self.start.frame=CGRectMake(CGRectGetMinX(r)+12,CGRectGetMaxY(r)-48,CGRectGetWidth(r)-24,44);
    self.reportButton.frame=self.guestRunning?CGRectMake(CGRectGetMaxX(r)-144,CGRectGetMinY(r),140,34):CGRectMake(CGRectGetMaxX(r)-150,CGRectGetMinY(r)+76,140,38);
    self.importButton.frame=CGRectMake(CGRectGetMinX(r)+12,CGRectGetMaxY(r)-96,CGRectGetWidth(r)-24,44);
}
- (void)showBootReport{
    NSDictionary *last=[NSDictionary dictionaryWithContentsOfURL:bootJournal()]?:@{};
    NSMutableDictionary *report=[@{@"lastStage":last,@"imports":self.auditResult?:@{},@"environment":self.environmentResult?:@{},@"menuVerified":@NO} mutableCopy];
    FO3RenderStats r=fo3_render_stats();
    report[@"render"]=@{@"submitted":@(r.submissions),@"gpuCompleted":@(r.completed),@"gpuFailed":@(r.failed),@"presented":@(r.presented),@"withoutDrawable":@(r.without_drawable),@"decodedLevels":@(r.decoded_textures),@"textureFailures":@(r.texture_failures),@"peakUploadBytes":@(r.peak_upload)};
    report[@"input"]=[self.controls inputReport];
    FO3AudioStats audio=fo3_audio_stats();
    report[@"media"]=@{@"engineStarts":@(audio.events[FO3_AUDIO_START]),@"engineErrors":@(audio.events[FO3_AUDIO_ERROR]),@"interruptions":@(audio.events[FO3_AUDIO_INTERRUPT]),@"routeChanges":@(audio.events[FO3_AUDIO_ROUTE]),@"renderedPCMFrames":@(audio.rendered_frames),@"invalidCallbacks":@(audio.invalid_callbacks),@"movieOpens":@(audio.events[FO3_VIDEO_OPEN]),@"missingMovieCaches":@(audio.events[FO3_VIDEO_MISSING]),@"decodedMovieFrames":@(audio.events[FO3_VIDEO_DECODE]),@"movieErrors":@(audio.events[FO3_VIDEO_ERROR]),@"vorbisOpens":@(audio.events[FO3_VORBIS_OPEN]),@"vorbisErrors":@(audio.events[FO3_VORBIS_ERROR]),@"vorbisDecodedBytes":@(audio.vorbis_bytes),@"audibilityVerified":@NO,
#ifdef FNV_HAVE_VORBIS
        @"vorbisLinked":@YES
#else
        @"vorbisLinked":@NO
#endif
    };
    NSString *summary=[report description];
    UIActivityViewController *share=[[UIActivityViewController alloc] initWithActivityItems:@[summary] applicationActivities:nil];
    share.popoverPresentationController.sourceView=self.reportButton;share.popoverPresentationController.sourceRect=self.reportButton.bounds;
    [self presentViewController:share animated:YES completion:nil];
}
- (void)inactive:(NSNotification *)note{(void)note;[self.controls endInput];fo3_surface_active(NO);if(self.started)fnv_media_active(0);}
- (void)active:(NSNotification *)note{(void)note;fo3_surface_active(YES);if(self.started)fnv_media_active(1);if(self.guestRunning)[self.controls beginInput];}
- (void)dealloc{[NSNotificationCenter.defaultCenter removeObserver:self];}
#ifdef FO3_PRIVATE_AOT
- (void)importFolder{
    if(self.started||!self.gameData)return;
    UIDocumentPickerViewController *p=[[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeFolder] asCopy:NO];
    p.delegate=self;[self presentViewController:p animated:YES completion:nil];
}
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls{
    (void)controller;NSURL *url=urls.firstObject;if(!url)return;
    self.start.enabled=NO;self.importButton.enabled=NO;self.status.text=@"Checking local game files…";
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        @autoreleasepool {
            BOOL access=[url startAccessingSecurityScopedResource];NSError *coordError=nil;__block NSError *error=nil;__block NSString *result=nil;
            NSFileCoordinator *coordinator=[[NSFileCoordinator alloc] initWithFilePresenter:nil];
            [coordinator coordinateReadingItemAtURL:url options:0 error:&coordError byAccessor:^(NSURL *u){result=[self.gameData importFolder:u error:&error];}];
            if(access)[url stopAccessingSecurityScopedResource];
            NSString *status=result?result:@"Import failed";if(!result&&error)status=error.localizedDescription;
            dispatch_async(dispatch_get_main_queue(),^{self.status.text=status;self.start.enabled=YES;self.importButton.enabled=YES;});
        }
    });
}
#endif
- (void)startHost{
    if(self.started)return;
    self.started=YES;self.start.enabled=NO;self.importButton.enabled=NO;
    self.status.text=@"Preparing one-shot native host…";
    fo3_native_host_stage("preflight",0);
    fnv_display_configure_scaled(960,540,100);fnv_graphics_configure(FNV_UPSCALER_BILINEAR,0);fnv_display_set_max_fps(30);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        @autoreleasepool {
            NSString *failure=nil;NSString *exe=nil;NSData *bytes=nil;
#ifdef FO3_PRIVATE_AOT
            NSDictionary *env=[self.gameData runtimeEnvironment];exe=[env[@"FNV_ROOT"] stringByAppendingPathComponent:@"Fallout3.exe"];
            bytes=[NSData dataWithContentsOfFile:exe options:NSDataReadingMappedIfSafe error:NULL];
            if(!bytes||bytes.length>128u*1024u*1024u)failure=@"Import a supported executable first";
            if(!failure){
                unsigned char digest[CC_SHA256_DIGEST_LENGTH];CC_SHA256(bytes.bytes,(CC_LONG)bytes.length,digest);
                NSMutableString *hex=[NSMutableString string];for(unsigned i=0;i<sizeof digest;i++)[hex appendFormat:@"%02x",digest[i]];
                if(![hex isEqualToString:@FO3_AOT_SHA256])failure=@"EXE does not match the statically linked AOT identity";
            }
            if(!failure){
                NSDictionary *report=FO3PrepareEnvironment(env);
                dispatch_async(dispatch_get_main_queue(),^{self.environmentResult=report;});
                if(![report[@"ready"] boolValue])failure=[NSString stringWithFormat:@"Environment: %@",[report[@"errors"] componentsJoinedByString:@"; "]];
                else for(NSString *key in env)setenv(key.UTF8String,env[key].UTF8String,1);
            }
#else
            uint8_t fixture[FO3_FIXTURE_SIZE];fo3_host_fixture_bytes(fixture);bytes=[NSData dataWithBytes:fixture length:sizeof fixture];
            NSString *dir=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
            if(![NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL])failure=@"Fixture folder creation failed";
            exe=[dir stringByAppendingPathComponent:@"Fallout3.exe"];
            if(!failure&&![bytes writeToFile:exe atomically:YES])failure=@"Fixture write failed";
            setenv("FNV_ROOT",dir.UTF8String,1);setenv("FNV_USER_DIR",dir.UTF8String,1);
#endif
            FO3BootAudit audit={0};char detail[256];
            if(!failure&&!fo3_boot_audit(bytes.bytes,bytes.length,&audit,detail,sizeof detail))failure=[NSString stringWithFormat:@"PE/import preflight: %s",detail];
            FO3PEInfo info=audit.pe;
            NSDictionary *coverage=@{@"imports":@(info.imports),@"resolved":@(audit.resolved),@"missing":@(audit.missing),@"firstMissing":[NSString stringWithUTF8String:audit.first_missing]?:@"",@"TLSDirectory":@(info.has_tls),@"delayImports":@(info.has_delay_imports)};
            dispatch_async(dispatch_get_main_queue(),^{self.auditResult=coverage;});
            if(!failure&&!rt_has_fn(info.entry))failure=@"Entry missing from native AOT table";
#ifdef FO3_PRIVATE_AOT
            if(!failure&&info.entry!=FO3_AOT_ENTRY)failure=@"AOT entry mismatch";
#endif
            setenv("FNV_SCRIPT_EXT","0",1);setenv("FNV_STEAM_DISABLE","1",1);setenv("FNV_NO_TICKFIX","1",1);
            unsetenv("FNV_HEADLESS");
#ifndef FO3_PRIVATE_AOT
            setenv("FO3_RENDER_FIXTURE","1",1);
#endif
            if(failure){fo3_native_host_stage("preflight-rejected",0);dispatch_async(dispatch_get_main_queue(),^{self.status.text=failure;self.started=NO;self.start.enabled=YES;self.importButton.enabled=YES;});return;}
            fo3_native_host_stage("preflight-accepted",audit.missing);
            dispatch_async(dispatch_get_main_queue(),^{self.status.text=[NSString stringWithFormat:@"Native host running… %u/%u static imports resolved",audit.resolved,info.imports];});
            char *argv[]={(char *)"Fallout3NativeHost",(char *)exe.fileSystemRepresentation,NULL};
#ifdef FO3_PRIVATE_AOT
            dispatch_async(dispatch_get_main_queue(),^{
                self.guestRunning=YES;self.start.hidden=YES;self.importButton.hidden=YES;
                self.status.hidden=YES;[self.view setNeedsLayout];
                if(UIApplication.sharedApplication.applicationState==UIApplicationStateActive)[self.controls beginInput];
            });
#endif
            int rc=fnv_run_game(2,argv);
#ifdef FO3_PRIVATE_AOT
            NSString *result=[NSString stringWithFormat:@"Guest entry returned, host status %d. This does not certify gameplay.",rc];
#else
            NSString *result=[NSString stringWithFormat:@"%@: %u/%d native host checks\nFailure: %s · host status %d",rc==0&&fo3_host_fixture_result()?@"PASS":@"FAIL",fo3_host_fixture_passed(),FO3_FIXTURE_CHECKS,fo3_host_fixture_failure(),rc];
            result=[result stringByAppendingFormat:@"\nD3D9: %s (%d) · Input: %d/6",fo3_render_fixture_detail(),fo3_host_fixture_render_result(),fo3_host_fixture_input_result()];
            result=[result stringByAppendingFormat:@"\nDirectSound offline: %d/%d (%s)",fo3_host_fixture_audio_result(),FO3_AUDIO_CHECKS,fo3_audio_fixture_failure()];
            [NSFileManager.defaultManager removeItemAtPath:exe.stringByDeletingLastPathComponent error:NULL];
#endif
            dispatch_async(dispatch_get_main_queue(),^{self.guestRunning=NO;[self.controls endInput];self.status.hidden=NO;self.status.text=result;});
        }
    });
}
@end
@interface FO3NativeApp : UIResponder<UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation FO3NativeApp
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options{
    self.window=[[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController=[FO3NativeController new];[self.window makeKeyAndVisible];return YES;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(FO3NativeApp.class));}}
