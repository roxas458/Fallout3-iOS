#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <CommonCrypto/CommonDigest.h>
#import "NativeSurface.h"
#import "GameData.h"
#import "FNVNativeMedia.h"
#include "FNVDisplay.h"
#include "PEImage.h"
#include "host.h"
#include <stdlib.h>
#include <unistd.h>
#ifdef FO3_PRIVATE_AOT
#include "AOTIdentity.h"
#else
#include "HostFixture.h"
#endif
extern int fnv_run_game(int argc,char **argv);
extern int rt_has_fn(uint32_t address);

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
@property(nonatomic,strong) FO3GameData *gameData;
@property(nonatomic,assign) BOOL started;
@end
@implementation FO3NativeController
- (void)viewDidLoad{
    [super viewDidLoad];self.view.backgroundColor=UIColor.blackColor;
    self.surfaceView=[FO3NativeView new];[self.view addSubview:self.surfaceView];
    fo3_install_surface((CAMetalLayer *)self.surfaceView.layer);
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
    self.status.text=@"Native host 0.10.1 — original synthetic PE and Win32 import test only. No game code.";
    [self.start setTitle:@"Run native host fixture" forState:UIControlStateNormal];
#endif
    [self.view addSubview:self.status];[self.view addSubview:self.start];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(inactive:) name:UIApplicationWillResignActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(active:) name:UIApplicationDidBecomeActiveNotification object:nil];
}
- (void)viewDidLayoutSubviews{
    [super viewDidLayoutSubviews];self.surfaceView.frame=self.view.bounds;
    CGRect r=UIEdgeInsetsInsetRect(self.view.bounds,self.view.safeAreaInsets);
    self.status.frame=CGRectMake(CGRectGetMinX(r)+12,CGRectGetMinY(r)+8,CGRectGetWidth(r)-24,64);
    self.start.frame=CGRectMake(CGRectGetMinX(r)+12,CGRectGetMaxY(r)-48,CGRectGetWidth(r)-24,44);
    self.importButton.frame=CGRectMake(CGRectGetMinX(r)+12,CGRectGetMaxY(r)-96,CGRectGetWidth(r)-24,44);
}
- (void)inactive:(NSNotification *)note{(void)note;fo3_surface_active(NO);if(self.started)fnv_media_active(0);}
- (void)active:(NSNotification *)note{(void)note;fo3_surface_active(YES);if(self.started)fnv_media_active(1);}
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
            if(!failure)for(NSString *key in env)setenv(key.UTF8String,env[key].UTF8String,1);
#else
            uint8_t fixture[FO3_FIXTURE_SIZE];fo3_host_fixture_bytes(fixture);bytes=[NSData dataWithBytes:fixture length:sizeof fixture];
            NSString *dir=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
            if(![NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL])failure=@"Fixture folder creation failed";
            exe=[dir stringByAppendingPathComponent:@"Fallout3.exe"];
            if(!failure&&![bytes writeToFile:exe atomically:YES])failure=@"Fixture write failed";
            setenv("FNV_ROOT",dir.UTF8String,1);setenv("FNV_USER_DIR",dir.UTF8String,1);
#endif
            FO3PEInfo info;char detail[256];
            if(!failure&&!fo3_pe_inspect(bytes.bytes,bytes.length,&info,NULL,NULL,detail,sizeof detail))failure=[NSString stringWithFormat:@"PE preflight: %s",detail];
            if(!failure&&!rt_has_fn(info.entry))failure=@"Entry missing from native AOT table";
#ifdef FO3_PRIVATE_AOT
            if(!failure&&info.entry!=FO3_AOT_ENTRY)failure=@"AOT entry mismatch";
#endif
            setenv("FNV_SCRIPT_EXT","0",1);setenv("FNV_STEAM_DISABLE","1",1);setenv("FNV_NO_TICKFIX","1",1);
            unsetenv("FNV_HEADLESS");
            if(failure){dispatch_async(dispatch_get_main_queue(),^{self.status.text=failure;});return;}
            dispatch_async(dispatch_get_main_queue(),^{self.status.text=@"Native host running (one attempt per process)…";});
            char *argv[]={(char *)"Fallout3NativeHost",(char *)exe.fileSystemRepresentation,NULL};
            int rc=fnv_run_game(2,argv);
#ifdef FO3_PRIVATE_AOT
            NSString *result=[NSString stringWithFormat:@"Guest entry returned, host status %d. This does not certify gameplay.",rc];
#else
            NSString *result=[NSString stringWithFormat:@"%@: %u/%d native host checks\nFailure: %s · host status %d",rc==0&&fo3_host_fixture_result()?@"PASS":@"FAIL",fo3_host_fixture_passed(),FO3_FIXTURE_CHECKS,fo3_host_fixture_failure(),rc];
            [NSFileManager.defaultManager removeItemAtPath:exe.stringByDeletingLastPathComponent error:NULL];
#endif
            dispatch_async(dispatch_get_main_queue(),^{self.status.text=result;});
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
