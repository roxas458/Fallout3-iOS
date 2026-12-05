#pragma once
#import <Foundation/Foundation.h>

@interface FO3GameData : NSObject
// Serial caller only. All imported data stays inside Application Support.
- (instancetype)initWithError:(NSError **)error;
- (NSString *)installationStatus;
- (NSString *)importFolder:(NSURL *)folder error:(NSError **)error;
- (NSDictionary<NSString *, NSString *> *)runtimeEnvironment;
@end
