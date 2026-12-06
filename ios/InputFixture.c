#include "InputFixture.h"
#include "TouchInput.h"
#include "FNVPad.h"
#include "com.h"
enum { DI8_CREATE_DEVICE_SLOT=3, DI8_DEVICE_GET_STATE_SLOT=9 };
static const char *failure="not run";
const char *fo3_input_fixture_failure(void){return failure;}
static uint32_t call(CPU *c,uint32_t target,const uint32_t *args,unsigned n,int *ok){
    if(!target){*ok=0;return 0xffffffffu;}
    uint32_t sp=REG(c,R_ESP),next=sp-4*(n+1);
    SETREG(c,R_ESP,next);P32(next,0x401010);
    for(unsigned i=0;i<n;i++)P32(next+4+4*i,args[i]);
    rt_call(c,target);
    if(REG(c,R_ESP)!=sp){*ok=0;SETREG(c,R_ESP,sp);}
    return REG(c,R_EAX);
}
static uint32_t method(uint32_t obj,unsigned slot){return obj?G32(G32(obj)+4*slot):0;}
// Verify fixture ABI against the actual host COM thunk before calling.
static int method_named(uint32_t obj,unsigned slot,const char *name){
    uint32_t target=method(obj,slot);
    if(target<IMPORT_THUNK_BASE||(target-IMPORT_THUNK_BASE)%4)return 0;
    uint32_t index=(target-IMPORT_THUNK_BASE)/4;
    return index<(uint32_t)host_import_count&&strcmp(host_imports[index].name,name)==0&&host_imports[index].fn!=NULL;
}
int fo3_input_fixture(CPU *c){
    int ok=1,passed=0;
#define RUN(target,...) call(c,target,(const uint32_t[]){__VA_ARGS__},sizeof((const uint32_t[]){__VA_ARGS__})/sizeof(uint32_t),&ok)
#define VERIFY(test,msg) do{if(!(test)||!ok){failure=msg;goto done;}}while(0)
    uint32_t p=gmalloc(512);
    VERIFY(p,"scratch allocation");
    ShimFn create=host_find_shim("dinput8.dll","DirectInput8Create");
    ShimFn xget=host_find_shim("xinput1_3.dll","XInputGetState");
    VERIFY(create&&xget,"input imports");
    VERIFY(RUN(host_thunk("fixture!DirectInput8Create",create),0u,0x800u,0u,p,0u)==0,"DirectInput8Create");
    uint32_t di=G32(p);
    VERIFY(method_named(di,DI8_CREATE_DEVICE_SLOT,"IDirectInput8A::CreateDevice"),"DirectInput8 vtable ABI");
    P32(p+4,0x6f1d2b61u);
    VERIFY(RUN(method(di,DI8_CREATE_DEVICE_SLOT),di,p+4,p+8,0u)==0,"keyboard create");
    uint32_t kb=G32(p+8);
    P32(p+4,0x6f1d2b60u);
    VERIFY(RUN(method(di,DI8_CREATE_DEVICE_SLOT),di,p+4,p+12,0u)==0,"mouse create");
    uint32_t mouse=G32(p+12);
    VERIFY(method_named(kb,DI8_DEVICE_GET_STATE_SLOT,"IDirectInputDevice8A::GetDeviceState")&&method_named(mouse,DI8_DEVICE_GET_STATE_SLOT,"IDirectInputDevice8A::GetDeviceState"),"DirectInput device vtable ABI");
    fo3_touch_menu_mode(0);fo3_touch_reset();
    fo3_touch_move(0.8f,-0.8f);fo3_touch_action(FO3_INTERACT,1);
    VERIFY(RUN(method(kb,DI8_DEVICE_GET_STATE_SLOT),kb,256u,p+32)==0&&MEM[p+32+0x11]&&MEM[p+32+0x20]&&MEM[p+32+0x12],"DirectInput keyboard state");passed++;
    fo3_touch_menu_mode(1);fo3_touch_move(-0.9f,0);fo3_touch_action(FO3_INTERACT,1);
    VERIFY(RUN(method(kb,DI8_DEVICE_GET_STATE_SLOT),kb,256u,p+32)==0&&MEM[p+32+0xcb]&&MEM[p+32+0x1c]&&!MEM[p+32+0x11]&&!MEM[p+32+0x12],"menu transition");passed++;
    fo3_touch_menu_mode(0);fo3_touch_look(9,-4,1);fo3_touch_action(FO3_PRIMARY,1);
    VERIFY(RUN(method(mouse,DI8_DEVICE_GET_STATE_SLOT),mouse,20u,p+32)==0&&G32(p+32)==9u&&G32(p+36)==(uint32_t)-4&&MEM[p+44],"DirectInput mouse state");passed++;
    fo3_touch_look(5,5,1);fo3_touch_reset();
    VERIFY(RUN(method(mouse,DI8_DEVICE_GET_STATE_SLOT),mouse,20u,p+32)==0&&!G32(p+32)&&!G32(p+36)&&!MEM[p+44],"focus reset");passed++;
    FNVPadState s={0};s.buttons=0x1000;s.lx=12000;s.ry=-9000;
    uint32_t thunk=host_thunk("fixture!XInputGetState",xget);
    fnv_pad_physical_state(&s,1);
    VERIFY(RUN(thunk,0u,p+32)==0,"XInput connected");
    FNVPadState actual;memcpy(&actual,MEM+p+32,sizeof actual);
    VERIFY(actual.buttons==s.buttons&&actual.lx==s.lx&&actual.ry==s.ry,"XInput state");passed++;
    fnv_pad_physical_state(NULL,0);
    VERIFY(RUN(thunk,0u,p+32)==1167u,"XInput disconnected");passed++;
    failure="none";
done:
    fo3_touch_reset();fo3_touch_menu_mode(0);fnv_pad_physical_state(NULL,0);
    if(p)gfree(p);
    return passed;
#undef VERIFY
#undef RUN
}
