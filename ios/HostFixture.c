#include "HostFixture.h"
#include "host.h"
#include "com.h"
#include "RenderFixture.h"
#include "InputFixture.h"
#include "AudioFixture.h"
#include <stdlib.h>
#include <unistd.h>
#include <string.h>
// Original synthetic PE32 data image; translated entry is handwritten C.
enum { PID,TID,SETERR,GETERR,QPF,QPC,TLSALLOC,TLSSET,TLSGET,TLSFREE,
       HEAP,ALLOC,FREE,EVENT,WAIT,SET,RESET,CLOSE,IMPORT_COUNT };
static const char *names[]={
 "GetCurrentProcessId","GetCurrentThreadId","SetLastError","GetLastError",
 "QueryPerformanceFrequency","QueryPerformanceCounter","TlsAlloc","TlsSetValue",
 "TlsGetValue","TlsFree","GetProcessHeap","HeapAlloc","HeapFree","CreateEventA",
 "WaitForSingleObject","SetEvent","ResetEvent","CloseHandle"
};
_Static_assert(sizeof names/sizeof names[0]==IMPORT_COUNT,"Import count");
static void w16(uint8_t *p,unsigned v){p[0]=v;p[1]=v>>8;}
static void w32(uint8_t *p,unsigned v){for(int i=0;i<4;i++)p[i]=v>>(i*8);}
void fo3_host_fixture_bytes(uint8_t f[FO3_FIXTURE_SIZE]){
    memset(f,0,FO3_FIXTURE_SIZE);w16(f,0x5a4d);w32(f+0x3c,0x80);
    w32(f+0x80,0x4550);w16(f+0x84,0x14c);w16(f+0x86,1);w16(f+0x94,224);
    uint8_t *o=f+0x98;w16(o,0x10b);w32(o+16,0x1000);w32(o+28,0x400000);
    w32(o+56,0x2000);w32(o+60,0x200);w32(o+92,16);
    w32(o+104,0x1100);w32(o+108,40);
    uint8_t *s=o+224;memcpy(s,".text",5);w32(s+8,0xe00);w32(s+12,0x1000);
    w32(s+16,0xe00);w32(s+20,0x200);w32(s+36,0x60000020);
    uint8_t *d=f+0x300;w32(d,0x1140);w32(d+12,0x1200);w32(d+16,0x11a0);
    memcpy(f+0x400,"KERNEL32.dll",13);
    unsigned offset=0x440;
    for(unsigned i=0;i<IMPORT_COUNT;i++){
        w32(f+0x340+4*i,offset+0xe00);
        memcpy(f+offset+2,names[i],strlen(names[i])+1);
        offset+=(unsigned)((strlen(names[i])+4)&~1u);
    }
}
static unsigned passed;
static const char *failure="not run";
static int render_result=-1,input_result=-1,audio_result=-1;
int fo3_host_fixture_audio_result(void){return audio_result;}
int fo3_host_fixture_input_result(void){return input_result;}
int fo3_host_fixture_render_result(void){return render_result;}
static uint32_t invoke(CPU *c,unsigned index,const uint32_t *args,unsigned n,int *ok){
    uint32_t sp=REG(c,R_ESP),callsp=sp-4*(n+1);
    SETREG(c,R_ESP,callsp);P32(callsp,0x401010);
    for(unsigned i=0;i<n;i++)P32(callsp+4*(i+1),args[i]);
    rt_call(c,G32(0x4011a0+4*index));
    if(REG(c,R_ESP)!=sp){*ok=0;SETREG(c,R_ESP,sp);}
    return REG(c,R_EAX);
}
static void entry(CPU *c){
    if(getenv("FO3_TRAP_FIXTURE")){rt_call(c,host_thunk("FO3MissingFixture",NULL));return;}
    int ok=1;
#define CALL(i,...) invoke(c,i,(const uint32_t[]){0,##__VA_ARGS__}+1,(unsigned)(sizeof((const uint32_t[]){0,##__VA_ARGS__})/sizeof(uint32_t)-1),&ok)
#define CHECK(test,label) do {if(!(test)||!ok){failure=label;return;}++passed;}while(0)
    int bound=host_import_count==IMPORT_COUNT&&host_shimmed_count()==IMPORT_COUNT;
    for(unsigned i=0;i<IMPORT_COUNT;i++)if(G32(0x4011a0+4*i)!=IMPORT_THUNK_BASE+4*i)bound=0;
    CHECK(bound,"IAT bindings");
    uint32_t pid=CALL(PID),tid=CALL(TID);
    CHECK(pid==(uint32_t)getpid()&&tid!=0&&tid==G32(REG(c,272)+0x24),"process/thread identity");
    CALL(SETERR,1234u);
    CHECK(CALL(GETERR)==1234u,"last error");
    uint32_t q=0x401a00;uint64_t freq=0,first=0,second=0;
    int qok=CALL(QPF,q)==1;memcpy(&freq,MEM+q,8);
    qok=qok&&(CALL(QPC,q)==1);memcpy(&first,MEM+q,8);
    qok=qok&&(CALL(QPC,q)==1);memcpy(&second,MEM+q,8);
    CHECK(qok&&freq==10000000ull&&first>0&&second>=first,"monotonic timer");
    uint32_t slot=CALL(TLSALLOC);
    CHECK(slot!=0xffffffffu&&CALL(TLSSET,slot,0x1234u)==1&&CALL(TLSGET,slot)==0x1234u&&CALL(TLSFREE,slot)==1,"TLS round trip");
    uint32_t heap=CALL(HEAP),p=CALL(ALLOC,heap,0u,64u);
    if(p)P32(p,0x456789abu);
    CHECK(heap&&p&&G32(p)==0x456789abu&&CALL(FREE,heap,0u,p)==1,"guest heap");
    uint32_t event=CALL(EVENT,0u,1u,0u,0u);
    CHECK(event&&CALL(WAIT,event,0u)==258u&&CALL(SET,event)==1&&CALL(WAIT,event,0u)==0&&CALL(RESET,event)==1&&CALL(WAIT,event,0u)==258u&&CALL(CLOSE,event)==1,"event synchronization");
    input_result=fo3_input_fixture(c);
    audio_result=fo3_audio_fixture(c);
    if(getenv("FO3_RENDER_FIXTURE"))render_result=fo3_render_fixture(c);
    failure="none";RET(c,0,0);
#undef CHECK
#undef CALL
}
const uint32_t rt_fn_addr[]={0x401000u};
const GuestFn rt_fn_ptr[]={entry};
const int rt_fn_count=1;
int fo3_host_fixture_result(void){return passed==FO3_FIXTURE_CHECKS;}
unsigned fo3_host_fixture_passed(void){return passed;}
const char *fo3_host_fixture_failure(void){return failure;}
