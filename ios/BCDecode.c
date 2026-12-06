#include "BCDecode.h"
#include <string.h>
#define FCC(a,b,c,d) ((uint32_t)(a)|((uint32_t)(b)<<8)|((uint32_t)(c)<<16)|((uint32_t)(d)<<24))
static unsigned kind(uint32_t f){
    switch(f){
    case FCC('D','X','T','1'):return 1;
    case FCC('D','X','T','2'):case FCC('D','X','T','3'):return 2;
    case FCC('D','X','T','4'):case FCC('D','X','T','5'):return 3;
    case FCC('A','T','I','1'):return 4;
    case FCC('A','T','I','2'):return 5;
    default:return 0;
    }
}
unsigned fo3_bc_block_bytes(uint32_t f){unsigned k=kind(f);return k==1||k==4?8:k?16:0;}
static void rgb565(unsigned v,uint8_t c[4]){
    unsigned r=v>>11,g=(v>>5)&63,b=v&31;
    c[0]=(uint8_t)((r<<3)|(r>>2));c[1]=(uint8_t)((g<<2)|(g>>4));c[2]=(uint8_t)((b<<3)|(b>>2));c[3]=255;
}
static void color(const uint8_t *b,int force,uint8_t out[16][4]){
    unsigned a=b[0]|(unsigned)b[1]<<8,z=b[2]|(unsigned)b[3]<<8;
    uint8_t p[4][4];rgb565(a,p[0]);rgb565(z,p[1]);
    for(unsigned j=0;j<3;j++){
        p[2][j]=(uint8_t)(a>z||force?(2*p[0][j]+p[1][j])/3:(p[0][j]+p[1][j])/2);
        p[3][j]=(uint8_t)(a>z||force?(p[0][j]+2*p[1][j])/3:0);
    }
    p[2][3]=255;p[3][3]=(a>z||force)?255:0;
    for(unsigned i=0;i<16;i++)memcpy(out[i],p[(b[4+i/4]>>(2*(i%4)))&3],4);
}
static void channel(const uint8_t *b,uint8_t out[16]){
    unsigned p[8]={b[0],b[1]};
    if(p[0]>p[1])for(unsigned i=1;i<=6;i++)p[i+1]=((7-i)*p[0]+i*p[1])/7;
    else {for(unsigned i=1;i<=4;i++)p[i+1]=((5-i)*p[0]+i*p[1])/5;p[6]=0;p[7]=255;}
    uint64_t bits=0;for(unsigned i=0;i<6;i++)bits|=(uint64_t)b[i+2]<<(8*i);
    for(unsigned i=0;i<16;i++)out[i]=(uint8_t)p[(bits>>(3*i))&7];
}
int fo3_bc_decode(uint32_t f,const uint8_t *src,size_t src_size,size_t pitch,uint32_t w,uint32_t h,uint8_t *dst,size_t dst_size){
    unsigned k=kind(f),block=fo3_bc_block_bytes(f);
    if(!k||!src||!dst||!w||!h||w>8192||h>8192)return 0;
    size_t bx=(w+3)/4,by=(h+3)/4,row=bx*block;
    if(pitch<row||pitch>src_size||by-1>(src_size-row)/pitch||dst_size<(size_t)w*h*4)return 0;
    for(size_t y=0;y<by;y++)for(size_t x=0;x<bx;x++){
        const uint8_t *b=src+y*pitch+x*block;
        uint8_t px[16][4],alpha[16],second[16];
        if(k<=3){
            color(b+(k==1?0:8),k!=1,px);
            if(k==2)for(unsigned i=0;i<16;i++)px[i][3]=(uint8_t)(((b[i/2]>>(4*(i%2)))&15)*17);
            if(k==3){channel(b,alpha);for(unsigned i=0;i<16;i++)px[i][3]=alpha[i];}
        }else{
            channel(b,alpha);if(k==5)channel(b+8,second);
            for(unsigned i=0;i<16;i++){
                px[i][0]=k==5?second[i]:alpha[i];px[i][1]=alpha[i];px[i][2]=k==5?255:alpha[i];px[i][3]=255;
            }
        }
        for(unsigned j=0;j<4;j++)for(unsigned i=0;i<4;i++)if(x*4+i<w&&y*4+j<h)
            memcpy(dst+((y*4+j)*w+x*4+i)*4,px[4*j+i],4);
    }
    return 1;
}

int fo3_bc_decode_strip(uint32_t f,const uint8_t *src,size_t size,size_t pitch,uint32_t w,uint32_t h,uint32_t y,uint32_t rows,uint8_t *dst,size_t dst_size){
    if(!src||!pitch||!w||!h||w>8192||h>8192||y>=h||y%4||!rows||rows>h-y||(rows%4&&rows!=h-y))return 0;
    size_t blockrow=y/4;
    if(blockrow>size/pitch)return 0;
    size_t off=blockrow*pitch;
    return fo3_bc_decode(f,src+off,size-off,pitch,w,rows,dst,dst_size);
}
