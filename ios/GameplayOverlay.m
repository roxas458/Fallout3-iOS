#import "GameplayOverlay.h"
#import "TouchSurface.h"
#import <GameController/GameController.h>
#include "TouchInput.h"
#include "FNVPad.h"
#include <math.h>

static int16_t axis(float x){return (int16_t)lrintf(fmaxf(-1,fminf(1,isfinite(x)?x:0))*32767);}
static uint8_t trigger(float x){return (uint8_t)lrintf(fmaxf(0,fminf(1,isfinite(x)?x:0))*255);}
@interface FO3GameplayOverlay ()
@property(nonatomic,strong) FO3TouchSurface *surface;
@property(nonatomic,strong) UISegmentedControl *mode;
@property(nonatomic,strong) UIButton *menu;
@property(nonatomic,strong) UISlider *sensitivity;
@property(nonatomic,strong) UILabel *padStatus;
@property(nonatomic,strong) CADisplayLink *link;
@property(nonatomic,assign) BOOL enabledInput,menuMode,padSeen,padInput;
@property(nonatomic,assign) NSUInteger maxTouches;
@property(nonatomic,assign) uint64_t ticks;
@end
@implementation FO3GameplayOverlay
- (instancetype)initWithFrame:(CGRect)frame{
    if(!(self=[super initWithFrame:frame]))return nil;
    self.backgroundColor=UIColor.clearColor;
    self.surface=[[FO3TouchSurface alloc] initWithFrame:CGRectZero];
    self.surface.backgroundColor=UIColor.clearColor;self.surface.opaque=NO;self.surface.gameplay=YES;
    self.mode=[[UISegmentedControl alloc] initWithItems:@[@"Touch",@"Controller"]];
    self.mode.selectedSegmentIndex=0;
    [self.mode addTarget:self action:@selector(modeChanged) forControlEvents:UIControlEventValueChanged];
    self.menu=[UIButton buttonWithType:UIButtonTypeSystem];
    [self.menu setTitle:@"Menu keys: off" forState:UIControlStateNormal];
    [self.menu addTarget:self action:@selector(toggleMenu) forControlEvents:UIControlEventTouchUpInside];
    self.sensitivity=[UISlider new];self.sensitivity.minimumValue=0.25;self.sensitivity.maximumValue=4;
    float saved=[NSUserDefaults.standardUserDefaults floatForKey:@"FO3TouchSensitivity"];
    self.sensitivity.value=saved>=0.25&&saved<=4?saved:1;self.surface.sensitivity=self.sensitivity.value;
    self.sensitivity.accessibilityLabel=@"Look sensitivity";
    [self.sensitivity addTarget:self action:@selector(sensitivityChanged) forControlEvents:UIControlEventValueChanged];
    self.padStatus=[UILabel new];self.padStatus.font=[UIFont systemFontOfSize:11];self.padStatus.textColor=UIColor.whiteColor;self.padStatus.textAlignment=NSTextAlignmentCenter;
    for(UIView *v in @[self.surface,self.mode,self.menu,self.sensitivity,self.padStatus])[self addSubview:v];
    self.hidden=YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(disconnect:) name:GCControllerDidDisconnectNotification object:nil];
    return self;
}
- (void)layoutSubviews{
    [super layoutSubviews];
    CGFloat w=CGRectGetWidth(self.bounds),h=CGRectGetHeight(self.bounds);
    CGFloat a=MIN(180,w*0.32),b=MIN(132,w*0.25),c=MIN(145,w*0.24);
    self.mode.frame=CGRectMake(4,4,a,32);
    self.menu.frame=CGRectMake(a+8,4,b,32);
    self.sensitivity.frame=CGRectMake(w-c-8,4,c,32);
    self.padStatus.frame=CGRectMake(4,37,w-8,17);
    self.surface.frame=CGRectMake(0,55,w,MAX(1,h-55));
}
- (void)beginInput{
    if(self.enabledInput)return;
    self.enabledInput=YES;self.hidden=NO;
    fo3_touch_menu_mode(self.menuMode);[self modeChanged];
    self.link=[CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
    [self.link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)endInput{
    [self.link invalidate];self.link=nil;self.enabledInput=NO;
    [self.surface reset];fo3_touch_menu_mode(0);fnv_pad_physical_state(NULL,0);
    self.hidden=YES;
}
- (void)modeChanged{
    [self.surface reset];fnv_pad_physical_state(NULL,0);
    BOOL touch=self.mode.selectedSegmentIndex==0;
    self.surface.hidden=!touch;self.surface.userInteractionEnabled=touch;
    self.menu.enabled=touch;self.sensitivity.enabled=touch;
    if(touch){fo3_touch_menu_mode(self.menuMode);self.padStatus.text=@"";}
    else self.padStatus.text=@"Connect an extended game controller";
}
- (void)toggleMenu{
    [self.surface reset];self.menuMode=!self.menuMode;self.surface.menuMode=self.menuMode;
    fo3_touch_menu_mode(self.menuMode);
    [self.menu setTitle:self.menuMode?@"Menu keys: on":@"Menu keys: off" forState:UIControlStateNormal];
    [self.surface setNeedsDisplay];
}
- (void)sensitivityChanged{
    self.surface.sensitivity=self.sensitivity.value;
    [NSUserDefaults.standardUserDefaults setFloat:self.sensitivity.value forKey:@"FO3TouchSensitivity"];
}
- (void)disconnect:(NSNotification *)note{(void)note;fnv_pad_physical_state(NULL,0);}
- (void)tick:(CADisplayLink *)link{
    (void)link;if(!self.enabledInput||UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return;
    self.ticks++;
    NSUInteger touches=self.surface.actionTouches.count+(self.surface.moveTouch?1:0)+(self.surface.lookTouch?1:0);
    self.maxTouches=MAX(self.maxTouches,touches);
    if(self.mode.selectedSegmentIndex==0)return;
    GCExtendedGamepad *pad=nil;
    for(GCController *c in GCController.controllers)if(c.extendedGamepad){pad=c.extendedGamepad;break;}
    if(!pad){fnv_pad_physical_state(NULL,0);self.padStatus.text=@"Controller disconnected — select Touch to continue";return;}
    FNVPadState s={0};
    s.lx=axis(pad.leftThumbstick.xAxis.value);s.ly=axis(pad.leftThumbstick.yAxis.value);
    s.rx=axis(pad.rightThumbstick.xAxis.value);s.ry=axis(pad.rightThumbstick.yAxis.value);
    s.left_trigger=trigger(pad.leftTrigger.value);s.right_trigger=trigger(pad.rightTrigger.value);
    if(pad.dpad.up.pressed)s.buttons|=0x0001;if(pad.dpad.down.pressed)s.buttons|=0x0002;
    if(pad.dpad.left.pressed)s.buttons|=0x0004;if(pad.dpad.right.pressed)s.buttons|=0x0008;
    if(pad.buttonMenu.pressed)s.buttons|=0x0010;if(pad.buttonOptions.pressed)s.buttons|=0x0020;
    if(pad.leftThumbstickButton.pressed)s.buttons|=0x0040;if(pad.rightThumbstickButton.pressed)s.buttons|=0x0080;
    if(pad.leftShoulder.pressed)s.buttons|=0x0100;if(pad.rightShoulder.pressed)s.buttons|=0x0200;
    if(pad.buttonA.pressed)s.buttons|=0x1000;if(pad.buttonB.pressed)s.buttons|=0x2000;
    if(pad.buttonX.pressed)s.buttons|=0x4000;if(pad.buttonY.pressed)s.buttons|=0x8000;
    fnv_pad_physical_state(&s,1);
    self.padSeen=YES;
    if(s.buttons||s.left_trigger>32||s.right_trigger>32||abs(s.lx)>4096||abs(s.ly)>4096||abs(s.rx)>4096||abs(s.ry)>4096)self.padInput=YES;
    self.padStatus.text=@"Controller connected";
}
- (NSDictionary *)inputReport{
    return @{@"mode":self.mode.selectedSegmentIndex==0?@"touch":@"controller",@"menuKeys":@(self.menuMode),@"sensitivity":@(self.sensitivity.value),@"maxSimultaneousTouchesObserved":@(self.maxTouches),@"controllerObserved":@(self.padSeen),@"controllerInputObserved":@(self.padInput),@"activePolls":@(self.ticks)};
}
- (void)dealloc{[self.link invalidate];[NSNotificationCenter.defaultCenter removeObserver:self];}
@end
