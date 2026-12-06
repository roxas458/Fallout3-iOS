#include "HostFixture.h"
#include "host.h"
#include <unistd.h>
#include <string.h>
// Original synthetic PE32 data fixture; no Windows machine code is executed.
static void w16(uint8_t *p,unsigned v){p[0]=v;p[1]=v>>8;}
static void w32(uint8_t *p,unsigned v){for(int i=0;i<4;i++)p[i]=v>>(i*8);}
void fo3_host_fixture_bytes(uint8_t f[1024]){
    memset(f,0,1024);w16(f,0x5a4d);w32(f+0x3c,0x80);
    w32(f+0x80,0x4550);w16(f+0x84,0x14c);w16(f+0x86,1);w16(f+0x94,224);
    uint8_t *o=f+0x98;w16(o,0x10b);w32(o+16,0x1000);w32(o+28,0x400000);
    w32(o+56,0x2000);w32(o+60,0x200);w32(o+92,16);
    w32(o+104,0x1100);w32(o+108,40);
    uint8_t *s=o+224;memcpy(s,".text",5);w32(s+8,0x200);w32(s+12,0x1000);
    w32(s+16,0x200);w32(s+20,0x200);w32(s+36,0x60000020);
    uint8_t *d=f+0x300;w32(d,0x1140);w32(d+12,0x1160);w32(d+16,0x1150);
    w32(f+0x340,0x1170);w32(f+0x344,0x1190);
    memcpy(f+0x360,"KERNEL32.dll",13);memcpy(f+0x372,"GetCurrentProcessId",20);
    memcpy(f+0x392,"GetCurrentThreadId",19);
}
static int passed;
static void entry(CPU *c){
    const uint32_t originalSP=REG(c,R_ESP);
    // Actual IAT entries are patched by upstream host.c.
    if(host_import_count!=2||host_shimmed_count()!=2)return;
    if(G32(0x401150)!=IMPORT_THUNK_BASE||G32(0x401154)!=IMPORT_THUNK_BASE+4)return;
    SETREG(c,R_ESP,originalSP-4);P32(originalSP-4,0x401010);
    rt_call(c,G32(0x401150));
    if(REG(c,R_EAX)!=(uint32_t)getpid()||REG(c,R_ESP)!=originalSP)return;
    SETREG(c,R_ESP,originalSP-4);P32(originalSP-4,0x401020);
    rt_call(c,G32(0x401154));
    if(REG(c,R_EAX)!=G32(REG(c,272)+0x24)||!REG(c,R_EAX)||REG(c,R_ESP)!=originalSP)return;
    passed=1;RET(c,0,0);
}
const uint32_t rt_fn_addr[]={0x401000u};
const GuestFn rt_fn_ptr[]={entry};
const int rt_fn_count=1;
int fo3_host_fixture_result(void){return passed;}
