#import "TouchController.h"
#import <GameController/GameController.h>
#include "TouchInput.h"
#include "input.h"
#include "FNVPad.h"
#include <math.h>
#include <stdlib.h>

static int16_t axis(float x) { return (int16_t)lrintf(fmaxf(-1,fminf(1,x))*32767); }
static uint8_t trigger(float x) { return (uint8_t)lrintf(fmaxf(0,fminf(1,x))*255); }

@interface FO3TouchSurface : UIView
@property(nonatomic,strong) UITouch *moveTouch;
@property(nonatomic,strong) UITouch *lookTouch;
@property(nonatomic,strong) NSMapTable<UITouch *,NSNumber *> *actionTouches;
@property(nonatomic,assign) CGPoint movePoint;
@property(nonatomic,assign) CGPoint lookPoint;
@property(nonatomic,assign) float sensitivity;
- (void)reset;
@end
@implementation FO3TouchSurface
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self=[super initWithFrame:frame])) {
        self.multipleTouchEnabled=YES;
        self.backgroundColor=[UIColor colorWithWhite:0.09 alpha:1];
        self.actionTouches=[NSMapTable strongToStrongObjectsMapTable];
        self.sensitivity=1.0;
    }
    return self;
}
- (CGPoint)joystickCenter { return CGPointMake(self.bounds.size.width*0.17,self.bounds.size.height*0.68); }
- (CGFloat)radius { return MAX(24,MIN(self.bounds.size.height*0.27,self.bounds.size.width*0.12)); }
- (CGRect)actionRect:(NSUInteger)i {
    CGFloat w=self.bounds.size.width,h=self.bounds.size.height;
    CGFloat bw=MIN(78,w*0.105),bh=MIN(42,h*0.23);
    return CGRectMake(w*0.65+(i%3)*(bw+5),8+(i/3)*(bh+5),bw,bh);
}
- (void)drawRect:(CGRect)rect {
    (void)rect;
    CGPoint center=[self joystickCenter];CGFloat r=[self radius];
    [[UIColor colorWithWhite:1 alpha:0.16] setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(center.x-r,center.y-r,2*r,2*r)] fill];
    CGPoint knob=self.moveTouch?self.movePoint:center;
    [[UIColor colorWithRed:0.45 green:0.9 blue:0.55 alpha:0.85] setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(knob.x-r*0.35,knob.y-r*0.35,r*0.7,r*0.7)] fill];
    NSArray *names=@[@"Use",@"Jump",@"Reload",@"Sneak",@"Pip-Boy",@"V.A.T.S.",@"Menu",@"Primary",@"Secondary"];
    NSDictionary *attrs=@{NSForegroundColorAttributeName:UIColor.whiteColor,NSFontAttributeName:[UIFont systemFontOfSize:11 weight:UIFontWeightMedium]};
    for(NSUInteger i=0;i<names.count;i++){
        BOOL active=NO;
        for(NSNumber *n in self.actionTouches.objectEnumerator) if(n.unsignedIntegerValue==i){active=YES;break;}
        [(active?[UIColor colorWithRed:0.22 green:0.5 blue:0.29 alpha:1]:[UIColor colorWithWhite:0.2 alpha:1]) setFill];
        CGRect b=[self actionRect:i];
        [[UIBezierPath bezierPathWithRoundedRect:b cornerRadius:8] fill];
        NSString *s=names[i];CGSize sz=[s sizeWithAttributes:attrs];
        [s drawAtPoint:CGPointMake(CGRectGetMidX(b)-sz.width/2,CGRectGetMidY(b)-sz.height/2) withAttributes:attrs];
    }
    [@"Swipe here to look" drawAtPoint:CGPointMake(self.bounds.size.width*0.34,12) withAttributes:attrs];
}
- (void)updateMovement:(CGPoint)p {
    CGPoint c=[self joystickCenter];CGFloat r=[self radius];
    CGFloat x=(p.x-c.x)/r,y=(p.y-c.y)/r,d=hypot(x,y);
    if(d>1){x/=d;y/=d;}
    self.movePoint=CGPointMake(c.x+x*r,c.y+y*r);
    fo3_touch_move((float)x,(float)y);
}
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    for(UITouch *t in touches){
        CGPoint p=[t locationInView:self];
        BOOL button=NO;
        for(NSUInteger i=0;i<FO3_ACTION_COUNT;i++){
            if(!CGRectContainsPoint([self actionRect:i],p))continue;
            [self.actionTouches setObject:@(i) forKey:t];fo3_touch_action((FO3Action)i,1);button=YES;break;
        }
        if(button)continue;
        if(!self.moveTouch&&p.x<self.bounds.size.width*0.32){self.moveTouch=t;[self updateMovement:p];}
        else if(!self.lookTouch&&p.x>=self.bounds.size.width*0.32){self.lookTouch=t;self.lookPoint=p;}
    }
    [self setNeedsDisplay];
}
- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    for(UITouch *t in touches){
        CGPoint p=[t locationInView:self];
        if(t==self.moveTouch)[self updateMovement:p];
        else if(t==self.lookTouch){fo3_touch_look(p.x-self.lookPoint.x,p.y-self.lookPoint.y,self.sensitivity);self.lookPoint=p;}
    }
    [self setNeedsDisplay];
}
- (void)finish:(NSSet<UITouch *> *)touches {
    for(UITouch *t in touches){
        if(t==self.moveTouch){self.moveTouch=nil;fo3_touch_move(0,0);}
        if(t==self.lookTouch)self.lookTouch=nil;
        NSNumber *action=[self.actionTouches objectForKey:t];
        if(action){
            [self.actionTouches removeObjectForKey:t];
            BOOL held=NO;
            for(NSNumber *n in self.actionTouches.objectEnumerator)if([n isEqual:action]){held=YES;break;}
            if(!held)fo3_touch_action((FO3Action)action.unsignedIntegerValue,0);
        }
    }
    [self setNeedsDisplay];
}
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {(void)event;[self finish:touches];}
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {(void)event;[self finish:touches];}
- (void)reset {
    self.moveTouch=nil;self.lookTouch=nil;[self.actionTouches removeAllObjects];fo3_touch_reset();[self setNeedsDisplay];
}
@end

@interface FO3TouchController ()
@property(nonatomic,strong) FO3TouchSurface *surface;
@property(nonatomic,strong) UILabel *status;
@property(nonatomic,strong) UISlider *slider;
@property(nonatomic,strong) UIButton *closeButton;
@property(nonatomic,strong) CADisplayLink *link;
@property(nonatomic,assign) int checks;
@property(nonatomic,assign) int64_t totalX,totalY;
@property(nonatomic,assign) BOOL observedMove,observedLook,observedAction,observedPad,observedPadInput;
@property(nonatomic,assign) NSUInteger maxTouches;
@end
@implementation FO3TouchController
- (void)viewDidLoad {
    [super viewDidLoad];self.view.backgroundColor=UIColor.blackColor;
    self.checks=fo3_touch_selftest();
    self.surface=[[FO3TouchSurface alloc] initWithFrame:CGRectZero];
    self.status=[UILabel new];self.status.textColor=UIColor.whiteColor;self.status.font=[UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];self.status.numberOfLines=2;
    self.closeButton=[UIButton buttonWithType:UIButtonTypeSystem];[self.closeButton setTitle:@"Close" forState:UIControlStateNormal];[self.closeButton addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    self.slider=[UISlider new];self.slider.minimumValue=0.25;self.slider.maximumValue=4;
    float saved=[NSUserDefaults.standardUserDefaults floatForKey:@"FO3TouchSensitivity"];
    self.slider.value=saved>=0.25&&saved<=4?saved:1;self.surface.sensitivity=self.slider.value;
    self.slider.accessibilityLabel=@"Look sensitivity";
    [self.slider addTarget:self action:@selector(sensitivityChanged) forControlEvents:UIControlEventValueChanged];
    for(UIView *v in @[self.surface,self.status,self.slider,self.closeButton])[self.view addSubview:v];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(inactive:) name:UIApplicationWillResignActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(disconnected:) name:GCControllerDidDisconnectNotification object:nil];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];CGRect r=UIEdgeInsetsInsetRect(self.view.bounds,self.view.safeAreaInsets);
    CGFloat x=CGRectGetMinX(r),y=CGRectGetMinY(r),w=CGRectGetWidth(r),h=CGRectGetHeight(r);
    self.closeButton.frame=CGRectMake(x+4,y,65,38);
    self.slider.frame=CGRectMake(x+w-180,y,170,38);
    self.status.frame=CGRectMake(x+74,y,w-262,38);
    self.surface.frame=CGRectMake(x,y+42,w,MAX(1,h-42));
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    self.link=[CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
    [self.link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];[self.link invalidate];self.link=nil;
    if(self.reportHandler)self.reportHandler(@{@"syntheticChecksPassed":@(self.checks),@"syntheticChecksTotal":@6,
        @"movementObserved":@(self.observedMove),@"lookObserved":@(self.observedLook),@"actionObserved":@(self.observedAction),
        @"controllerConnectedObserved":@(self.observedPad),@"controllerInputObserved":@(self.observedPadInput),@"maxSimultaneousTouchesObserved":@(self.maxTouches)});
    [self.surface reset];fnv_pad_physical_state(NULL,0);
}
- (void)close {[self dismissViewControllerAnimated:YES completion:nil];}
- (void)sensitivityChanged {self.surface.sensitivity=self.slider.value;[NSUserDefaults.standardUserDefaults setFloat:self.slider.value forKey:@"FO3TouchSensitivity"];}
- (void)inactive:(NSNotification *)note {(void)note;[self.surface reset];fnv_pad_physical_state(NULL,0);}
- (void)disconnected:(NSNotification *)note {(void)note;fnv_pad_physical_state(NULL,0);}
- (void)tick:(CADisplayLink *)link {
    (void)link;
    if(UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return;
    GCExtendedGamepad *pad=nil;
    for(GCController *c in GCController.controllers)if(c.extendedGamepad){pad=c.extendedGamepad;break;}
    FNVPadState s={0};
    if(pad){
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
    }
    fnv_pad_physical_state(pad?&s:NULL,pad!=nil);
    uint8_t keys[256],buttons[8];int32_t dx,dy,dz;
    input_keyboard_state(keys);input_mouse_state(&dx,&dy,&dz,buttons);
    self.totalX+=dx;self.totalY+=dy;
    if(keys[0x11]||keys[0x1e]||keys[0x1f]||keys[0x20])self.observedMove=YES;
    if(dx||dy)self.observedLook=YES;
    if(self.surface.actionTouches.count)self.observedAction=YES;
    NSUInteger touches=self.surface.actionTouches.count+(self.surface.moveTouch?1:0)+(self.surface.lookTouch?1:0);
    self.maxTouches=MAX(self.maxTouches,touches);
    if(pad)self.observedPad=YES;
    if(pad&&(s.buttons||s.left_trigger>32||s.right_trigger>32||abs(s.lx)>4096||abs(s.ly)>4096||abs(s.rx)>4096||abs(s.ry)>4096))self.observedPadInput=YES;
    self.status.text=[NSString stringWithFormat:@"Checks %d/6 | %@%@%@%@ | Look %lld,%lld\nPad %@ | %04x | %.2fx",
       self.checks,keys[0x11]?@"W":@"-",keys[0x1e]?@"A":@"-",keys[0x1f]?@"S":@"-",keys[0x20]?@"D":@"-",
       (long long)self.totalX,(long long)self.totalY,pad?@"connected":@"none",(unsigned)s.buttons,self.slider.value];
    // This screen is a diagnostic consumer only. The real game must consume events instead.
    uint32_t ofs,data;for(int dev=0;dev<2;dev++)while(input_pop_event(dev,&ofs,&data,-1)){}
}
- (void)dealloc {[NSNotificationCenter.defaultCenter removeObserver:self];}
@end
