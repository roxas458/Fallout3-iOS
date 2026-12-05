#include "PEImage.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int span(size_t length,uint64_t offset,uint64_t count) {
    return offset<=length && count<=length-offset;
}
static uint16_t u16(const uint8_t *p){return (uint16_t)p[0]|(uint16_t)((uint16_t)p[1]<<8);}
static uint32_t u32(const uint8_t *p){return (uint32_t)p[0]|((uint32_t)p[1]<<8)|((uint32_t)p[2]<<16)|((uint32_t)p[3]<<24);}
static const char *cstring(const uint8_t *image,size_t length,uint32_t offset) {
    if(!offset||offset>=length)return NULL;
    size_t max=length-offset;if(max>1024)max=1024;
    return memchr(image+offset,0,max)&&image[offset]?(const char *)image+offset:NULL;
}
int fo3_pe_inspect(const uint8_t *file,size_t length,FO3PEInfo *info,
                   FO3ImportVisitor visitor,void *context,char *error,size_t error_size) {
    uint8_t *image=NULL;FO3PEInfo result={0};const char *why="Invalid arguments";
#define REQUIRE(test,msg) do {if(!(test)){why=msg;goto failed;}}while(0)
    REQUIRE(file&&info,"Invalid arguments");
    memset(info,0,sizeof *info);
    REQUIRE(span(length,0,64)&&u16(file)==0x5a4d,"Invalid DOS header");
    uint32_t pe=u32(file+0x3c);
    REQUIRE(span(length,pe,24)&&u32(file+pe)==0x00004550,"Invalid PE signature");
    REQUIRE(u16(file+pe+4)==0x014c,"Expected x86 image");
    uint16_t count=u16(file+pe+6),optional=u16(file+pe+20);
    uint64_t op=(uint64_t)pe+24,section=op+optional;
    REQUIRE(count>0&&count<=96&&optional>=96&&span(length,op,optional)&&span(length,section,40u*count),"Invalid section table");
    REQUIRE(u16(file+op)==0x10b,"Expected PE32 optional header");
    uint32_t entry=u32(file+op+16),base=u32(file+op+28),size=u32(file+op+56),headers=u32(file+op+60),dirs=u32(file+op+92);
    REQUIRE(base>=0x10000&&size>0&&size<=128u*1024u*1024u&&(uint64_t)base+size<=0x40000000u,"Image exceeds supported guest image range");
    REQUIRE(headers>=section+40u*count&&span(length,0,headers)&&headers<=size&&entry<size,"Invalid image dimensions");
    REQUIRE(dirs<=16&&96u+8u*dirs<=optional,"Invalid data-directory table");
    image=calloc(1,size);REQUIRE(image,"Image allocation failed");
    memcpy(image,file,headers);
    int executable_entry=0;
    for(unsigned i=0;i<count;i++){
        const uint8_t *s=file+section+40u*i;
        uint32_t vs=u32(s+8),va=u32(s+12),rs=u32(s+16),rp=u32(s+20),flags=u32(s+36);
        uint32_t extent=vs?vs:rs,take=rs<extent?rs:extent;
        REQUIRE(span(length,rp,rs)&&span(size,va,extent)&&(!extent||va>=headers),"Section outside file or image");
        for(unsigned j=0;j<i&&extent;j++){
            const uint8_t *p=file+section+40u*j;
            uint32_t lo=u32(p+12),n=u32(p+8);if(!n)n=u32(p+16);
            REQUIRE(!n||(uint64_t)va+extent<=lo||(uint64_t)lo+n<=va,"Overlapping virtual sections");
        }
        if(take)memcpy(image+va,file+rp,take);
        if((flags&0x20000000u)&&entry>=va&&(uint64_t)entry<((uint64_t)va+extent))executable_entry=1;
    }
    REQUIRE(executable_entry,"Entry point outside executable section");
    result.base=base;result.entry=base+entry;result.image_size=size;result.sections=count;
    result.has_tls=dirs>9&&u32(file+op+96+9*8)!=0;
    result.has_delay_imports=dirs>13&&u32(file+op+96+13*8)!=0;
    uint32_t imp=dirs>1?u32(file+op+104):0,imp_size=dirs>1?u32(file+op+108):0;
    if(imp){
        REQUIRE(imp_size>=20&&span(size,imp,imp_size),"Invalid import directory");
        int terminated=0;
        for(uint64_t d=imp;d+20<=(uint64_t)imp+imp_size;d+=20){
            uint32_t ilt=u32(image+d),name=u32(image+d+12),iat=u32(image+d+16);
            if(!ilt&&!name&&!iat&&!u32(image+d+4)&&!u32(image+d+8)){terminated=1;break;}
            const char *dll=cstring(image,size,name);
            REQUIRE(dll&&iat,"Invalid import descriptor");
            if(!ilt)ilt=iat;
            REQUIRE(++result.libraries<=512,"Too many import libraries");
            for(uint64_t offset=0;;offset+=4){
                REQUIRE(span(size,(uint64_t)ilt+offset,4)&&span(size,(uint64_t)iat+offset,4),"Import thunk outside image");
                uint32_t item=u32(image+ilt+offset);
                if(!item)break;
                REQUIRE(++result.imports<=4096,"Too many imports");
                if(item&0x80000000u){
                    REQUIRE((item&0x7fff0000u)==0,"Invalid import ordinal");
                    if(visitor)visitor(context,dll,NULL,(uint16_t)item);
                }else{
                    REQUIRE(span(size,item,3),"Import name outside image");
                    const char *symbol=cstring(image,size,item+2);
                    REQUIRE(symbol,"Unterminated import name");
                    if(visitor)visitor(context,dll,symbol,0);
                }
            }
        }
        REQUIRE(terminated,"Unterminated import directory");
    }else REQUIRE(!imp_size,"Import directory missing RVA");
    free(image);*info=result;if(error&&error_size)error[0]=0;return 1;
failed:
    free(image);if(error&&error_size)snprintf(error,error_size,"%s",why);return 0;
#undef REQUIRE
}
