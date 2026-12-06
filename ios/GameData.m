#import "GameData.h"
#import <CommonCrypto/CommonDigest.h>
#include <string.h>

static BOOL fail(NSError **error, NSString *message) {
    if (error) *error = [NSError errorWithDomain:@"Fallout3iOS.GameData" code:1
        userInfo:@{NSLocalizedDescriptionKey:message}];
    return NO;
}
static NSURL *child(NSURL *url, NSString *name) { return [url URLByAppendingPathComponent:name]; }
static NSArray<NSURLResourceKey> *keys(void) {
    return @[NSURLIsDirectoryKey, NSURLIsRegularFileKey, NSURLIsSymbolicLinkKey];
}
static BOOL safeItem(NSURL *url, BOOL *isDirectory, NSError **error) {
    NSDictionary *v = [url resourceValuesForKeys:keys() error:error];
    if (!v) return NO;
    if ([v[NSURLIsSymbolicLinkKey] boolValue] ||
        (![v[NSURLIsDirectoryKey] boolValue] && ![v[NSURLIsRegularFileKey] boolValue]))
        return fail(error, [NSString stringWithFormat:@"Unsupported file type: %@", url.lastPathComponent]);
    *isDirectory = [v[NSURLIsDirectoryKey] boolValue];
    return YES;
}
static NSURL *findChild(NSURL *parent, NSString *name, NSError **error) {
    NSArray *items = [NSFileManager.defaultManager contentsOfDirectoryAtURL:parent includingPropertiesForKeys:keys() options:0 error:error];
    if (!items) return nil;
    NSURL *match = nil;
    for (NSURL *url in items) {
        if ([url.lastPathComponent caseInsensitiveCompare:name] != NSOrderedSame) continue;
        if (match) { fail(error, [NSString stringWithFormat:@"Ambiguous file name: %@", name]); return nil; }
        match = url;
    }
    return match;
}
static BOOL header(NSURL *url, const char *magic, NSError **error) {
    BOOL directory = NO;
    if (!url || !safeItem(url, &directory, error) || directory) return fail(error, @"Expected a regular game file");
    NSFileHandle *handle = [NSFileHandle fileHandleForReadingFromURL:url error:error];
    if (!handle) return NO;
    NSData *bytes = [handle readDataUpToLength:4 error:error];
    [handle closeFile];
    return (bytes.length == 4 && memcmp(bytes.bytes, magic, 4) == 0) ||
        fail(error, [NSString stringWithFormat:@"Unexpected header: %@", url.lastPathComponent]);
}
static NSString *exeHash(NSURL *url, NSError **error) {
    BOOL directory = NO;
    if (!url || !safeItem(url, &directory, error) || directory) { fail(error, @"Missing regular Fallout3.exe"); return nil; }
    NSFileHandle *handle = [NSFileHandle fileHandleForReadingFromURL:url error:error];
    if (!handle) return nil;
    CC_SHA256_CTX ctx; CC_SHA256_Init(&ctx);
    BOOL ok = YES;
    for (;;) {
        @autoreleasepool {
            NSData *data = [handle readDataUpToLength:1024*1024 error:error];
            if (!data) { ok = NO; break; }
            if (!data.length) break;
            CC_SHA256_Update(&ctx, data.bytes, (CC_LONG)data.length);
        }
    }
    [handle closeFile];
    if (!ok) return nil;
    unsigned char digest[CC_SHA256_DIGEST_LENGTH]; CC_SHA256_Final(digest, &ctx);
    NSMutableString *hex = [NSMutableString string];
    for (unsigned i=0; i<sizeof digest; ++i) [hex appendFormat:@"%02x", digest[i]];
    return hex;
}
static NSString *edition(NSString *hash) {
    if ([hash isEqualToString:@"df9f0e1ec2c5413a9cef2db2dde6d926b99707d528049af4eb15538587d55f99"]) return @"GOG 1.7.0.3";
    if ([hash isEqualToString:@"c3f97c2255fa041a851c17cf372d69aaadd8694e2dc4230ba556001bbfbd2f3e"]) return @"Steam 1.7.0.4";
    return nil;
}
static BOOL copyTree(NSURL *src, NSURL *dst, NSUInteger depth, NSError **error) {
    if (depth > 64) return fail(error, @"Data folder nesting exceeds limit");
    BOOL directory = NO;
    if (!safeItem(src, &directory, error)) return NO;
    NSFileManager *fm = NSFileManager.defaultManager;
    if (!directory) return [fm copyItemAtURL:src toURL:dst error:error];
    if (![fm createDirectoryAtURL:dst withIntermediateDirectories:NO attributes:nil error:error]) return NO;
    NSArray<NSURL *> *items = [fm contentsOfDirectoryAtURL:src includingPropertiesForKeys:keys() options:0 error:error];
    if (!items) return NO;
    NSMutableSet *seen = [NSMutableSet set];
    for (NSURL *item in items) {
        NSString *name = item.lastPathComponent;
        NSString *folded = [name.precomposedStringWithCanonicalMapping lowercaseStringWithLocale:[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]];
        if ([seen containsObject:folded] || [name containsString:@"\\"] || [name isEqualToString:@"."] || [name isEqualToString:@".."])
            return fail(error, [NSString stringWithFormat:@"Ambiguous or invalid name: %@", name]);
        [seen addObject:folded];
        if (!copyTree(item, child(dst,name), depth+1, error)) return NO;
    }
    return YES;
}
static NSDictionary *inspect(NSURL *root, NSError **error) {
    NSURL *exe = findChild(root, @"Fallout3.exe", error);
    NSString *hash = exe ? exeHash(exe,error) : nil;
    if (!hash) { if (error && !*error) fail(error, @"Fallout3.exe not found"); return nil; }
    NSString *version = edition(hash);
    if (!version) { fail(error, @"Unsupported Fallout3.exe identity; expected known GOG or Steam build"); return nil; }
    NSURL *data = findChild(root, @"Data", error);
    BOOL directory = NO;
    if (!data || !safeItem(data, &directory,error) || !directory) { fail(error, @"Data folder missing"); return nil; }
    NSURL *esm = findChild(data, @"Fallout3.esm", error);
    if (!header(esm,"TES4",error)) return nil;
    NSArray<NSURL *> *items = [NSFileManager.defaultManager contentsOfDirectoryAtURL:data includingPropertiesForKeys:keys() options:0 error:error];
    if (!items) return nil;
    NSUInteger bsa = 0, plugins = 0;
    for (NSURL *url in items) {
        NSString *ext = url.pathExtension.lowercaseString;
        if ([ext isEqualToString:@"bsa"]) { if (!header(url,"BSA\0",error)) return nil; ++bsa; }
        else if ([ext isEqualToString:@"esm"] || [ext isEqualToString:@"esp"]) { if (!header(url,"TES4",error)) return nil; ++plugins; }
    }
    if (!bsa) { fail(error, @"No BSA archives found"); return nil; }
    NSMutableArray *dlc = [NSMutableArray array];
    for (NSString *name in @[@"Anchorage",@"ThePitt",@"BrokenSteel",@"PointLookout",@"Zeta"]) {
        NSURL *plugin = findChild(data,[name stringByAppendingPathExtension:@"esm"],error);
        if (!plugin && error && *error) return nil;
        if (plugin) [dlc addObject:name];
    }
    return @{@"edition":version,@"sha256":hash,@"archives":@(bsa),@"plugins":@(plugins),@"dlcMasters":dlc};
}

@interface FO3GameData ()
@property(nonatomic,strong) NSURL *base;
@property(nonatomic,strong) NSURL *root;
@property(nonatomic,strong) NSURL *user;
@end

@implementation FO3GameData
- (instancetype)initWithError:(NSError **)error {
    if (!(self=[super init])) return nil;
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *support = [fm URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    if (!support) { fail(error,@"Application Support unavailable"); return nil; }
    self.base = child(support,@"Fallout3");
    self.root = child(self.base,@"Game");
    self.user = child(self.base,@"UserDocuments");
    for (NSURL *dir in @[self.base,self.user,child(self.user,@"My Games/Fallout3/Saves"),child(self.user,@"LocalAppData/Fallout3"),child(self.base,@"Logs")])
        if (![fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:error]) return nil;
    NSURL *backup = child(self.base,@"Game.previous");
    if ([fm fileExistsAtPath:backup.path] && ![fm fileExistsAtPath:self.root.path])
        if (![fm moveItemAtURL:backup toURL:self.root error:error]) return nil;
    return self;
}
- (NSDictionary<NSString *,NSString *> *)runtimeEnvironment {
    NSURL *profile = child(self.user,@"My Games/Fallout3");
    return @{@"FNV_ROOT":self.root.path,@"FNV_USER_DIR":self.user.path,
             @"FNV_SAVES_DIR":child(profile,@"Saves").path,@"FNV_PROFILE_INI_DIR":profile.path};
}
- (NSString *)installationStatus {
    NSDictionary *manifest = [NSDictionary dictionaryWithContentsOfURL:child(self.root,@"Import.plist")];
    if (!manifest || ![NSFileManager.defaultManager fileExistsAtPath:child(self.root,@"Fallout3.exe").path] ||
        ![NSFileManager.defaultManager fileExistsAtPath:child(self.root,@"Data").path]) return @"No validated game import";
    return [NSString stringWithFormat:@"%@ • %@ BSA • %@ plugins • %lu/5 DLC masters (headers only)",
        manifest[@"edition"],manifest[@"archives"],manifest[@"plugins"],(unsigned long)[manifest[@"dlcMasters"] count]];
}
- (NSString *)importFolder:(NSURL *)folder error:(NSError **)error {
    NSFileManager *fm = NSFileManager.defaultManager;
    BOOL directory = NO;
    if (!safeItem(folder,&directory,error) || !directory) { fail(error,@"Select the Fallout 3 installation folder"); return nil; }
    if (!inspect(folder,error)) return nil;
    NSURL *stage = child(self.base,[@"Import-" stringByAppendingString:NSUUID.UUID.UUIDString]);
    NSURL *backup = child(self.base,@"Game.previous");
    if (![fm createDirectoryAtURL:stage withIntermediateDirectories:NO attributes:nil error:error]) return nil;
    BOOL committed = NO;
    @try {
        NSURL *exe = findChild(folder,@"Fallout3.exe",error), *data = findChild(folder,@"Data",error);
        if (!exe || !data || !copyTree(exe,child(stage,@"Fallout3.exe"),0,error) ||
            !copyTree(data,child(stage,@"Data"),0,error)) return nil;
        NSURL *ini = findChild(folder,@"Fallout_default.ini",error);
        if (error && *error) return nil;
        if (ini) {
            BOOL isDir = NO;
            if (!safeItem(ini,&isDir,error) || isDir || !copyTree(ini,child(stage,@"Fallout_default.ini"),0,error)) return nil;
        }
        // Optional owner-local converted movies, kept separate from original Data.
        NSURL *media=findChild(folder,@"NativeMedia",error);
        if(error&&*error)return nil;
        if(media){
            BOOL isDir=NO;
            if(!safeItem(media,&isDir,error)||!isDir){fail(error,@"NativeMedia must be a folder");return nil;}
            NSURL *dest=child(stage,@"NativeMedia");
            if(![fm createDirectoryAtURL:dest withIntermediateDirectories:NO attributes:nil error:error])return nil;
            NSArray *items=[fm contentsOfDirectoryAtURL:media includingPropertiesForKeys:keys() options:0 error:error];
            if(!items)return nil;
            NSMutableSet *seen=[NSMutableSet set];
            for(NSURL *item in items){
                if(![item.pathExtension.lowercaseString isEqualToString:@"mp4"])continue;
                NSString *name=item.lastPathComponent,*folded=name.lowercaseString;
                BOOL folderItem=NO;
                if([seen containsObject:folded]||[name containsString:@"\\"]||!safeItem(item,&folderItem,error)||folderItem){
                    fail(error,@"Invalid or duplicate NativeMedia movie");return nil;
                }
                [seen addObject:folded];
                if(!copyTree(item,child(dest,name),0,error))return nil;
            }
        }
        NSDictionary *manifest = inspect(stage,error);
        if (!manifest) return nil;
        if (![manifest writeToURL:child(stage,@"Import.plist") error:error]) return nil;
        if ([fm fileExistsAtPath:backup.path] && ![fm removeItemAtURL:backup error:error]) return nil;
        BOOL hadGame = [fm fileExistsAtPath:self.root.path];
        if (hadGame && ![fm moveItemAtURL:self.root toURL:backup error:error]) return nil;
        if (![fm moveItemAtURL:stage toURL:self.root error:error]) {
            if (hadGame) [fm moveItemAtURL:backup toURL:self.root error:nil];
            return nil;
        }
        committed = YES;
        [self.root setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
        if (hadGame) [fm removeItemAtURL:backup error:nil];
        return [self installationStatus];
    } @finally {
        if (!committed) [fm removeItemAtURL:stage error:nil];
    }
}
@end
