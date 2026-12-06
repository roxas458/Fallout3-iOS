#include "AudioFixture.h"
#include "FNVNativeMedia.h"
#include "com.h"
#include <math.h>
#include <stdlib.h>
static const char *failure="not run";
const char *fo3_audio_fixture_failure(void){return failure;}
static uint32_t method(uint32_t obj,unsigned slot){return obj?G32(G32(obj)+4*slot):0;}
static uint32_t call(CPU *c,uint32_t target,const uint32_t *args,unsigned n,int *ok){
    if(!target){*ok=0;return 0xffffffffu;}
    uint32_t sp=REG(c,R_ESP),next=sp-4*(n+1);SETREG(c,R_ESP,next);P32(next,0x401010);
    for(unsigned i=0;i<n;i++)P32(next+4+4*i,args[i]);
    rt_call(c,target);if(REG(c,R_ESP)!=sp){*ok=0;SETREG(c,R_ESP,sp);}
    return REG(c,R_EAX);
}
int fo3_audio_fixture(CPU *c){
    int ok=1,passed=0;uint32_t ds=0,buf=0,p=gmalloc(256);
    float l[8],r[8];
#define RUN(target,...) call(c,target,(const uint32_t[]){__VA_ARGS__},sizeof((const uint32_t[]){__VA_ARGS__})/sizeof(uint32_t),&ok)
#define CHECK(test,msg) do{if(!(test)||!ok){failure=msg;goto done;}}while(0)
    CHECK(p,"fixture allocation");
    memset(MEM+p,0,256);
    ShimFn create=host_find_shim("dsound.dll","DirectSoundCreate8");
    CHECK(create,"DirectSound import");
    setenv("FO3_AUDIO_OFFLINE","1",1);
    CHECK(RUN(host_thunk("fixture!DirectSoundCreate8",create),0u,p,0u)==0,"DirectSoundCreate8");
    ds=G32(p);
    CHECK(ds,"sound device");
    uint32_t desc=p+32,wfx=p+80;
    P32(desc,36);P32(desc+4,0x80);P32(desc+8,8);P32(desc+16,wfx);
    P32(wfx,0x00010001);P32(wfx+4,48000);P32(wfx+8,96000);P32(wfx+12,0x00100002);
    CHECK(RUN(method(ds,3),ds,desc,p+4,0u)==0&&G32(p+4),"PCM buffer creation");
    buf=G32(p+4);passed++;
    CHECK(RUN(method(buf,11),buf,6u,4u,p+8,p+12,p+16,p+20,0u)==0&&G32(p+12)==2&&G32(p+20)==2,"wraparound Lock");
    int16_t v=8192;memcpy(MEM+G32(p+8),&v,2);memcpy(MEM+G32(p+16),&v,2);
    CHECK(RUN(method(buf,19),buf,G32(p+8),2u,G32(p+16),2u)==0,"wraparound Unlock");passed++;
    CHECK(RUN(method(buf,11),buf,0u,8u,p+8,p+12,p+16,p+20,0u)==0&&G32(p+12)==8,"full Lock");
    for(unsigned i=0;i<4;i++)memcpy(MEM+G32(p+8)+2*i,&v,2);
    CHECK(RUN(method(buf,19),buf,G32(p+8),8u,0u,0u)==0,"full Unlock");
    CHECK(RUN(method(buf,12),buf,0u,0u,0u)==0,"Play");
    fnv_audio_mix(l,r,8,48000);
    CHECK(fabsf(l[0]-0.25f)<0.001f&&fabsf(r[0]-0.25f)<0.001f&&fabsf(l[4])<0.001f&&RUN(method(buf,9),buf,p+24)==0&&G32(p+24)==0,"PCM sample and end");passed++;
    CHECK(RUN(method(buf,13),buf,0u)==0&&RUN(method(buf,12),buf,0u,0u,1u)==0,"loop start");
    fnv_audio_mix(l,r,8,48000);
    CHECK(fabsf(l[7]-0.25f)<0.001f&&RUN(method(buf,9),buf,p+24)==0&&(G32(p+24)&5)==5,"loop status");passed++;
    CHECK(RUN(method(buf,18),buf)==0,"Stop");
    fnv_audio_mix(l,r,8,48000);
    CHECK(fabsf(l[0])<0.001f&&fabsf(r[0])<0.001f&&RUN(method(buf,9),buf,p+24)==0&&G32(p+24)==0,"stop silence");passed++;
    failure="none";
done:
    if(buf)RUN(method(buf,2),buf);
    if(ds)RUN(method(ds,2),ds);
    if(p)gfree(p);
    unsetenv("FO3_AUDIO_OFFLINE");
    return passed;
#undef CHECK
#undef RUN
}
