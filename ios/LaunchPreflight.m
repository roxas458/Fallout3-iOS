#import "LaunchPreflight.h"
#include "PEImage.h"

static void recordImport(void *context,const char *dll,const char *name,uint16_t ordinal) {
    NSMutableArray *imports=(__bridge NSMutableArray *)context;
    NSString *library=[NSString stringWithUTF8String:dll]?:@"<invalid DLL name>";
    NSString *symbol=name?([NSString stringWithUTF8String:name]?:@"<invalid symbol>"):
        [NSString stringWithFormat:@"#%u",(unsigned)ordinal];
    [imports addObject:[NSString stringWithFormat:@"%@!%@",library,symbol]];
}
NSString *FO3LaunchPreflight(NSDictionary<NSString *,NSString *> *environment) {
    NSString *root=environment[@"FNV_ROOT"],*user=environment[@"FNV_USER_DIR"];
    if(!root.length||!user.length)return @"Game storage unavailable";
    NSString *exe=[root stringByAppendingPathComponent:@"Fallout3.exe"];
    NSDictionary *manifest=[NSDictionary dictionaryWithContentsOfFile:[root stringByAppendingPathComponent:@"Import.plist"]];
    if(!manifest)return @"Import a validated Fallout 3 folder first";
    NSFileManager *fm=NSFileManager.defaultManager;
    NSError *error=nil;
    NSDictionary *attrs=[fm attributesOfItemAtPath:exe error:&error];
    if(!attrs||[attrs fileSize]>128ull*1024*1024||![attrs.fileType isEqualToString:NSFileTypeRegular])
        return error.localizedDescription?:@"Unsupported executable size/type";
    NSData *data=[NSData dataWithContentsOfFile:exe options:NSDataReadingMappedIfSafe error:&error];
    if(!data)return error.localizedDescription?:@"Executable read failed";
    NSMutableArray *imports=[NSMutableArray array];
    FO3PEInfo info;char detail[256];
    if(!fo3_pe_inspect(data.bytes,data.length,&info,recordImport,(__bridge void *)imports,detail,sizeof detail))
        return [NSString stringWithFormat:@"PE32 validation failed: %s",detail];
    BOOL directory=NO;
    for(NSString *path in @[environment[@"FNV_SAVES_DIR"]?:@"",environment[@"FNV_PROFILE_INI_DIR"]?:@""])
        if(![fm fileExistsAtPath:path isDirectory:&directory]||!directory)
            return @"User storage not ready";
    NSDictionary *report=@{
        @"edition":manifest[@"edition"]?:@"unknown",
        @"entry":@(info.entry),@"base":@(info.base),@"imageBytes":@(info.image_size),
        @"sections":@(info.sections),@"libraryCount":@(info.libraries),@"imports":imports,
        @"tlsPresent":@(info.has_tls),@"delayImportsPresent":@(info.has_delay_imports),
        @"aotLinked":@NO,@"gameExecuted":@NO
    };
    NSURL *logs=[NSURL fileURLWithPath:[[root stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"Logs"] isDirectory:YES];
    NSURL *reportURL=[logs URLByAppendingPathComponent:@"LaunchPreflight.plist"];
    BOOL saved=[report writeToURL:reportURL error:&error];
    return [NSString stringWithFormat:@"%@\nPE32 entry 0x%08x • %u sections\n%u imports / %u DLLs\n%@\nBlocked: AOT game host not linked.",
        report[@"edition"],info.entry,info.sections,info.imports,info.libraries,saved?@"Import report saved":@"Import report write failed"];
}
