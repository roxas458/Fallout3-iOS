#include "BCDecode.h"
#include <stdio.h>
#include <string.h>
#define F(a,b,c,d) ((uint32_t)(a)|((uint32_t)(b)<<8)|((uint32_t)(c)<<16)|((uint32_t)(d)<<24))
int main(void){
    uint8_t out[64],b[16]={0};unsigned count=0;
#define C(test) do{if(!(test)){fprintf(stderr,"BC decode check %u failed\n",count+1);return 1;}count++;}while(0)
    b[0]=0;b[1]=0xf8;
    C(fo3_bc_decode(F('D','X','T','1'),b,8,8,4,4,out,64)&&out[0]==255&&out[1]==0&&out[2]==0&&out[3]==255);
    memset(b,0,16);b[4]=255;
    C(fo3_bc_decode(F('D','X','T','1'),b,8,8,1,1,out,4)&&out[3]==0);
    memset(b,0,16);memset(b,0x88,8);b[9]=0xf8;
    C(fo3_bc_decode(F('D','X','T','3'),b,16,16,4,4,out,64)&&out[0]==255&&out[3]==136);
    memset(b,0,16);b[0]=200;b[1]=100;b[9]=0xf8;
    C(fo3_bc_decode(F('D','X','T','5'),b,16,16,4,4,out,64)&&out[0]==255&&out[3]==200);
    memset(b,0,16);b[0]=37;b[8]=192;
    C(fo3_bc_decode(F('A','T','I','1'),b,8,8,4,4,out,64)&&out[0]==37&&out[1]==37&&out[2]==37&&out[3]==255);
    C(fo3_bc_decode(F('A','T','I','2'),b,16,16,3,2,out,24)&&out[0]==192&&out[1]==37&&out[2]==255);
    C(!fo3_bc_decode(F('D','X','T','5'),b,15,16,4,4,out,64)&&!fo3_bc_decode(F('D','X','T','1'),b,8,8,4,4,out,63));
    printf("BC texture decoder: %u/7 checks passed\n",count);return count==7?0:1;
}
