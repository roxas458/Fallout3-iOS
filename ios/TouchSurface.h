#pragma once
#import <UIKit/UIKit.h>
@interface FO3TouchSurface : UIView
@property(nonatomic,strong) UITouch *moveTouch;
@property(nonatomic,strong) UITouch *lookTouch;
@property(nonatomic,strong) NSMapTable<UITouch *,NSNumber *> *actionTouches;
@property(nonatomic,assign) CGPoint movePoint;
@property(nonatomic,assign) CGPoint lookPoint;
@property(nonatomic,assign) float sensitivity;
@property(nonatomic,assign) BOOL gameplay;
@property(nonatomic,assign) BOOL menuMode;
- (void)reset;
@end
