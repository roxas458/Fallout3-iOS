#include "CrashJournal.h"
#include <stdatomic.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
static int journal=-1;
static _Atomic unsigned records;
int fo3_crash_open(const char *path){
    if(journal>=0||!path||!*path)return 0;
    int fd=open(path,O_WRONLY|O_CREAT|O_TRUNC|O_APPEND|O_CLOEXEC|O_NOFOLLOW,0600);
    if(fd<0)return 0;
    journal=fd;return 1;
}
static void safe_name(char *out,size_t cap,const char *in){
    size_t i=0;
    if(in)for(;i+1<cap&&in[i];i++){
        unsigned char c=(unsigned char)in[i];out[i]=c>=32&&c<=126?(char)c:'?';
    }
    out[i]=0;
}
static void append(const char *kind,int code,uint32_t addr,uint32_t eip,const char *dll,const char *name){
    unsigned count=atomic_load_explicit(&records,memory_order_relaxed);
    do{if(count>=64)return;}while(!atomic_compare_exchange_weak_explicit(&records,&count,count+1,memory_order_relaxed,memory_order_relaxed));
    if(journal<0)return;
    char d[64],n[96],line[320];safe_name(d,sizeof d,dll);safe_name(n,sizeof n,name);
    int len=snprintf(line,sizeof line,"%s code=%d guest=0x%08x eip=0x%08x import=%s!%s\n",kind,code,addr,eip,d,n);
    if(len>0&&(size_t)len<sizeof line){
        ssize_t result;
        do{result=write(journal,line,(size_t)len);}while(result<0&&errno==EINTR);
        if(result==len)(void)fsync(journal);
    }
}
void fo3_crash_trap(int code,uint32_t addr,uint32_t eip,const char *dll,const char *name){append("trap",code,addr,eip,dll,name);}
void fo3_crash_exit(uint32_t code){append("exit",(int)code,0,0,NULL,NULL);}
unsigned fo3_crash_count(void){return atomic_load_explicit(&records,memory_order_relaxed);}
int fo3_recovery_recommended(const char *stage){
    if(!stage||!*stage)return 0;
    return strcmp(stage,"host-returned")&&strcmp(stage,"entry-returned")&&strcmp(stage,"preflight-rejected");
}
