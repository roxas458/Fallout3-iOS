#import "DeviceReport.h"
NSDictionary *FO3StorageCheck(NSString *directory) {
    if(!directory.length)return @{@"status":@"not tested",@"detail":@"Storage unavailable"};
    NSURL *url=[[NSURL fileURLWithPath:directory isDirectory:YES]
        URLByAppendingPathComponent:[NSString stringWithFormat:@"FO3Validation-%@.tmp",NSUUID.UUID.UUIDString]];
    NSData *fixture=[@"FO3 0.9.2 sandbox round trip" dataUsingEncoding:NSUTF8StringEncoding];
    NSError *error=nil;
    if(![fixture writeToURL:url options:NSDataWritingAtomic error:&error])
        return @{@"status":@"failed",@"detail":@"Fixture write failed"};
    NSData *read=[NSData dataWithContentsOfURL:url options:0 error:&error];
    BOOL removed=[NSFileManager.defaultManager removeItemAtURL:url error:NULL];
    BOOL match=[read isEqualToData:fixture];
    return @{@"status":match&&removed?@"passed":@"failed",
        @"readMatches":@(match),@"fixtureRemoved":@(removed)};
}
NSURL *FO3ExportDeviceReport(NSDictionary *report,NSError **error) {
    NSData *json=[NSJSONSerialization dataWithJSONObject:report options:NSJSONWritingPrettyPrinted|NSJSONWritingSortedKeys error:error];
    if(!json)return nil;
    NSURL *dir=[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
    NSURL *url=[dir URLByAppendingPathComponent:[NSString stringWithFormat:@"FO3-DeviceReport-%@.json",NSUUID.UUID.UUIDString]];
    if(![json writeToURL:url options:NSDataWritingAtomic error:error])return nil;
    return url;
}
