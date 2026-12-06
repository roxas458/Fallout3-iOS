#include "compact_index.h"
#include <stdio.h>
#include <stdlib.h>
static uint32_t addresses[80000],index[FO3_DISPATCH_BUCKETS+1];
int main(void){
    for(unsigned i=0;i<80000;i++)addresses[i]=0x00400000u+17u*i;
    fo3_dispatch_build(addresses,80000,index);
    for(unsigned i=0;i<80000;i++)if(fo3_dispatch_find(addresses,index,addresses[i])!=(int)i||fo3_dispatch_find(addresses,index,addresses[i]+1)!=-1)return 1;
    const uint32_t edge[]={0,0xfffff,0x100000,0x80000000u,0xffffffffu};
    fo3_dispatch_build(edge,5,index);
    for(unsigned i=0;i<5;i++)if(fo3_dispatch_find(edge,index,edge[i])!=(int)i)return 1;
    if(fo3_dispatch_find(edge,index,0xfffffffeu)!=-1||fo3_dispatch_find(edge,index,0x200000)!=-1)return 1;
    fo3_dispatch_build(edge,0,index);
    if(fo3_dispatch_find(edge,index,0)!=-1)return 1;
    printf("Compact dispatch: 160000 hit/miss checks, boundary and empty tables; %zu index bytes\n",sizeof index);
    return 0;
}
