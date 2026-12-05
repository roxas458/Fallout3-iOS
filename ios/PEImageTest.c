#include "PEImage.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>
static void w16(unsigned char *p,unsigned v){p[0]=v;p[1]=v>>8;}
static void w32(unsigned char *p,unsigned v){for(int i=0;i<4;i++)p[i]=v>>(i*8);}
static void fixture(unsigned char f[1024]){
    memset(f,0,1024);w16(f,0x5a4d);w32(f+0x3c,0x80);
    w32(f+0x80,0x4550);w16(f+0x84,0x14c);w16(f+0x86,1);w16(f+0x94,224);
    unsigned char *o=f+0x98;w16(o,0x10b);w32(o+16,0x1000);w32(o+28,0x400000);
    w32(o+56,0x2000);w32(o+60,0x200);w32(o+92,16);
    w32(o+104,0x1100);w32(o+108,40);
    unsigned char *s=o+224;memcpy(s,".text",5);w32(s+8,0x200);w32(s+12,0x1000);
    w32(s+16,0x200);w32(s+20,0x200);w32(s+36,0x60000020);
    unsigned char *d=f+0x300;w32(d,0x1140);w32(d+12,0x1160);w32(d+16,0x1150);
    w32(f+0x340,0x1170);w32(f+0x344,0x80000007);
    memcpy(f+0x360,"TEST.dll",9);memcpy(f+0x372,"Sample",7);
}
static void visit(void *ctx,const char *dll,const char *name,uint16_t ordinal){
    int *n=ctx;assert(!strcmp(dll,"TEST.dll"));
    if(*n==0)assert(name&&!strcmp(name,"Sample")&&ordinal==0);
    if(*n==1)assert(!name&&ordinal==7);
    ++*n;
}
int main(void){
    unsigned char f[1024];FO3PEInfo i;char error[128];int n=0;
    fixture(f);assert(fo3_pe_inspect(f,sizeof f,&i,visit,&n,error,sizeof error));
    assert(i.entry==0x401000&&i.imports==2&&i.libraries==1&&n==2);
    assert(!fo3_pe_inspect(f,200,&i,NULL,NULL,error,sizeof error));
    fixture(f);w16(f+0x98,0x20b);assert(!fo3_pe_inspect(f,sizeof f,&i,NULL,NULL,error,sizeof error));
    fixture(f);w32(f+0x98+16,0x1800);assert(!fo3_pe_inspect(f,sizeof f,&i,NULL,NULL,error,sizeof error));
    fixture(f);w32(f+0x340,0x1fff);assert(!fo3_pe_inspect(f,sizeof f,&i,NULL,NULL,error,sizeof error));
    fixture(f);w32(f+0x98+108,20);assert(!fo3_pe_inspect(f,sizeof f,&i,NULL,NULL,error,sizeof error));
    puts("PE32 parser: 6 synthetic cases passed");return 0;
}
