#pragma once
#import <UIKit/UIKit.h>
// Main-thread-only touch/physical-controller bridge. Does not read or drain guest input queues.
@interface FO3GameplayOverlay : UIView
- (void)beginInput;
- (void)endInput;
- (NSDictionary *)inputReport;
@end
