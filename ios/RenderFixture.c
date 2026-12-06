#include "RenderFixture.h"
#include "com.h"
static const char *detail="not requested";
const char *fo3_render_fixture_detail(void){return detail;}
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
int fo3_render_fixture(CPU *c){
    int ok=1;
#define RUN(target,...) call(c,target,(const uint32_t[]){__VA_ARGS__},sizeof((const uint32_t[]){__VA_ARGS__})/sizeof(uint32_t),&ok)
#define VERIFY(test,msg) do{if(!(test)||!ok){detail=msg;return 0;}}while(0)
    ShimFn create=host_find_shim("d3d9.dll","Direct3DCreate9");
    VERIFY(create,"Direct3DCreate9 unavailable");
    uint32_t d3d=RUN(host_thunk("fixture!Direct3DCreate9",create),32u);
    VERIFY(d3d,"Direct3DCreate9 failed");
    uint32_t pp=gmalloc(128),out=pp+64;
    VERIFY(pp,"fixture scratch allocation failed");
    memset(MEM+pp,0,128);
    P32(pp,64);P32(pp+4,64);P32(pp+8,21);P32(pp+12,1);P32(pp+24,1);P32(pp+32,1);
    VERIFY(RUN(method(d3d,16),d3d,0u,1u,0u,0x40u,pp,out)==0,"CreateDevice failed");
    uint32_t dev=G32(out);
    VERIFY(dev,"device missing");
    VERIFY(RUN(method(dev,43),dev,0u,0u,1u,0xff20c040u,0x3f800000u,0u)==0,"Clear failed");
    VERIFY(RUN(method(dev,18),dev,0u,0u,0u,out)==0,"GetBackBuffer failed");
    uint32_t back=G32(out);
    VERIFY(back,"backbuffer missing");
    VERIFY(RUN(method(dev,36),dev,64u,64u,21u,2u,out,0u)==0,"CreateOffscreenPlainSurface failed");
    uint32_t staging=G32(out);
    VERIFY(staging,"staging surface missing");
    VERIFY(RUN(method(dev,32),dev,back,staging)==0,"GetRenderTargetData failed");
    VERIFY(RUN(method(staging,13),staging,out,0u,0u)==0,"LockRect failed");
    uint32_t pitch=G32(out),bits=G32(out+4);
    int match=bits&&pitch>=256&&G32(bits+32*pitch+32*4)==0xff20c040u;
    VERIFY(RUN(method(staging,14),staging)==0,"UnlockRect failed");
    VERIFY(match,"GPU readback pixel mismatch");
    VERIFY(RUN(method(dev,17),dev,0u,0u,0u,0u)==0,"Present failed");
    RUN(method(staging,2),staging);RUN(method(back,2),back);gfree(pp);
    VERIFY(ok,"COM stack mismatch");
    detail="D3D9 Clear, GPU readback and Present call passed";return 1;
#undef VERIFY
#undef RUN
}
