#define _POSIX_C_SOURCE 200809L
#include "CrashJournal.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
int main(void){
    if(fo3_recovery_recommended(NULL)||fo3_recovery_recommended("host-returned")||fo3_recovery_recommended("entry-returned")||fo3_recovery_recommended("preflight-rejected")||!fo3_recovery_recommended("entry-running")||!fo3_recovery_recommended("entry-trapped")||!fo3_recovery_recommended("host-failed"))return 1;
    char path[]="/tmp/fo3-journal-XXXXXX";int fd=mkstemp(path);if(fd<0)return 2;close(fd);
    if(!fo3_crash_open(path)){unlink(path);return 2;}
    fo3_crash_trap(8,0xfee00000u,0x401000,"test.dll","missing\nfunction");
    for(unsigned i=0;i<80;i++)fo3_crash_exit(i);
    FILE *f=fopen(path,"r");if(!f){unlink(path);return 2;}
    char line[320];unsigned lines=0;int first=0;
    while(fgets(line,sizeof line,f)){if(!lines)first=strstr(line,"code=8")&&strstr(line,"guest=0xfee00000")&&strstr(line,"test.dll!missing?function");lines++;}
    fclose(f);unlink(path);
    if(!first||lines!=64||fo3_crash_count()!=64)return 1;
    puts("Crash journal: classification, trap metadata, sanitized names and 64-record limit passed");return 0;
}
