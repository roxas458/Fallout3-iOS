#import <Foundation/Foundation.h>
#import "GameEnvironment.h"
static BOOL put(NSString *path,NSData *d){return [d writeToFile:path atomically:YES];}
int main(void){@autoreleasepool{
    NSFileManager *fm=NSFileManager.defaultManager;
    NSString *base=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSString *root=[base stringByAppendingPathComponent:@"Game"],*data=[root stringByAppendingPathComponent:@"Data"];
    NSString *user=[base stringByAppendingPathComponent:@"User"],*profile=[user stringByAppendingPathComponent:@"My Games/Fallout3"],*saves=[profile stringByAppendingPathComponent:@"Saves"];
    if(![fm createDirectoryAtPath:data withIntermediateDirectories:YES attributes:nil error:NULL])return 2;
    NSDictionary *env=@{@"FNV_ROOT":root,@"FNV_USER_DIR":user,@"FNV_PROFILE_INI_DIR":profile,@"FNV_SAVES_DIR":saves};
    unsigned checks=0;
    @try {
        NSData *esm=[NSData dataWithBytes:"TES4" length:4],*bsa=[NSData dataWithBytes:"BSA\0" length:4];
        if(!put([data stringByAppendingPathComponent:@"Fallout3.esm"],esm)||!put([data stringByAppendingPathComponent:@"Fixture.bsa"],bsa))return 2;
        NSData *ini=[@"[Archive]\nsArchiveList=fixture.BSA\n" dataUsingEncoding:NSUTF8StringEncoding];
        if(!put([root stringByAppendingPathComponent:@"Fallout_default.ini"],ini))return 2;
        NSDictionary *r=FO3PrepareEnvironment(env);
        if(![r[@"ready"] boolValue]||![r[@"configuredArchives"] isEqual:@1])return 1;checks++;
        NSString *target=[profile stringByAppendingPathComponent:@"Fallout.ini"];
        if(![[NSData dataWithContentsOfFile:target] isEqual:ini])return 1;checks++;
        NSData *custom=[@"[Archive]\nsArchiveList=Fixture.bsa\n; local change\n" dataUsingEncoding:NSUTF8StringEncoding];
        if(!put(target,custom)||![FO3PrepareEnvironment(env)[@"ready"] boolValue]||![[NSData dataWithContentsOfFile:target] isEqual:custom])return 1;checks++;
        [fm removeItemAtPath:[data stringByAppendingPathComponent:@"Fixture.bsa"] error:NULL];
        if([FO3PrepareEnvironment(env)[@"ready"] boolValue])return 1;checks++;
        printf("Environment fixture: %u/4 checks passed\n",checks);
    } @finally {[fm removeItemAtPath:base error:NULL];}
    return checks==4?0:1;
}}
