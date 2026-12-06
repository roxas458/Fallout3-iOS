#pragma once
#import <UIKit/UIKit.h>
@interface FO3TouchController : UIViewController
@property(nonatomic,copy) void (^reportHandler)(NSDictionary *result);
@end
