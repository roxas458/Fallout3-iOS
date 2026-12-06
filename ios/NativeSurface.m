#import "NativeSurface.h"
#import "FNVSurface.h"
#import "FNVAppleFG.h"
#import "FNVLSFG.h"
#import <Foundation/Foundation.h>

static CAMetalLayer *surface;
static NSCondition *activeCondition;
static BOOL active;
void fo3_install_surface(CAMetalLayer *value) {
    NSCAssert(NSThread.isMainThread,@"Install surface on UI thread");
    surface=value;
    activeCondition=[NSCondition new];
    active=YES;
}
void fo3_surface_active(BOOL value) {
    [activeCondition lock];active=value;[activeCondition broadcast];[activeCondition unlock];
}
static void onMain(dispatch_block_t block) {
    if(NSThread.isMainThread)block();else dispatch_sync(dispatch_get_main_queue(),block);
}
CAMetalLayer *fnv_surface(id<MTLDevice> device,CGSize size) {
    __block CAMetalLayer *result=nil;
    onMain(^{
        result=surface;
        result.device=device;result.pixelFormat=MTLPixelFormatBGRA8Unorm;
        result.framebufferOnly=YES;result.drawableSize=size;
    });
    return result;
}
void fnv_resize_surface(CGSize size) {
    onMain(^{if(size.width>0&&size.height>0)surface.drawableSize=size;});
}
void fnv_wait_active(void) {
    if(NSThread.isMainThread||!activeCondition)return;
    [activeCondition lock];while(!active)[activeCondition wait];[activeCondition unlock];
}
void *fnv_host_view(void) {return NULL;} // Desktop NSView backend is not linked.

// Optional desktop frame generators are deliberately disabled. No fake rendered frames.
int fnv_lsfg_mode(void){return 0;}
void fnv_lsfg_reset(void){}
id<MTLTexture> fnv_lsfg_encode(id<MTLDevice> dev,id<MTLCommandBuffer> cmd,id<MTLTexture> curr){return nil;}
BOOL fnv_apple_fg_is_available(id<MTLDevice> dev){return NO;}
void fnv_apple_fg_set_multiplier(int multiplier){}
FNVAppleFGOutput fnv_apple_fg_present(id<MTLDevice> dev,id<MTLCommandBuffer> cmd,id<MTLTexture> curr,id<MTLTexture> drawable,double dt){
    return (FNVAppleFGOutput){.status=FNVAppleFGInactive};
}
BOOL fnv_apple_fg_encode_extra(id<MTLCommandBuffer> cmd,int index,id<MTLTexture> drawable){return NO;}
void fnv_apple_fg_finish_extras(void){}
void fnv_apple_fg_reset(void){}
