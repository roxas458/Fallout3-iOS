#pragma once
#import <Foundation/Foundation.h>
// Validate owner-local resource headers, initialize missing profile files only.
// Caller serializes imports and preparation before the guest starts.
NSDictionary *FO3PrepareEnvironment(NSDictionary<NSString *,NSString *> *env);
