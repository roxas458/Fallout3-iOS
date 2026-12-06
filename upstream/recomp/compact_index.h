#pragma once
#include <stdint.h>
#define FO3_DISPATCH_BUCKETS 4096u
// Index over the high 12 bits of the full 32-bit address space.
// Call once for the immutable sorted AOT table; no heap allocation.
static inline void fo3_dispatch_build(const uint32_t *addresses,unsigned count,uint32_t index[FO3_DISPATCH_BUCKETS+1]){
    unsigned pos=0;
    for(unsigned b=0;b<FO3_DISPATCH_BUCKETS;b++){
        while(pos<count&&(addresses[pos]>>20)<b)pos++;
        index[b]=pos;
    }
    index[FO3_DISPATCH_BUCKETS]=count;
}
static inline int fo3_dispatch_find(const uint32_t *addresses,const uint32_t index[FO3_DISPATCH_BUCKETS+1],uint32_t a){
    unsigned b=a>>20,lo=index[b],hi=index[b+1];
    while(lo<hi){
        unsigned mid=lo+(hi-lo)/2;
        uint32_t v=addresses[mid];
        if(v==a)return (int)mid;
        if(v<a)lo=mid+1;else hi=mid;
    }
    return -1;
}
