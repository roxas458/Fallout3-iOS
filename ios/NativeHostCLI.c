#include "HostFixture.h"
#include "PEImage.h"
#include "BootAudit.h"
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
extern int fnv_run_game(int argc,char **argv);
int main(void){
    char dir[]="/tmp/fo3-native-host.XXXXXX";
    if(!mkdtemp(dir))return 2;
    char path[512];snprintf(path,sizeof path,"%s/Fallout3.exe",dir);
    uint8_t bytes[FO3_FIXTURE_SIZE];fo3_host_fixture_bytes(bytes);
    FO3PEInfo info;char detail[128];
    if(!fo3_pe_inspect(bytes,sizeof bytes,&info,NULL,NULL,detail,sizeof detail)){
        fprintf(stderr,"PE fixture preflight: %s\n",detail);rmdir(dir);return 2;
    }
    FO3BootAudit audit;
    if(!fo3_boot_audit(bytes,sizeof bytes,&audit,detail,sizeof detail)||audit.resolved!=18||audit.missing){
        fprintf(stderr,"Boot import audit failed (%u resolved, %u missing)\n",audit.resolved,audit.missing);rmdir(dir);return 2;
    }
    printf("Boot import audit: %u/%u resolved\n",audit.resolved,audit.pe.imports);
    FILE *file=fopen(path,"wb");if(!file){rmdir(dir);return 2;}
    size_t written=fwrite(bytes,1,sizeof bytes,file);int closed=fclose(file);
    if(written!=sizeof bytes||closed){unlink(path);rmdir(dir);return 2;}
    setenv("FNV_ROOT",dir,1);setenv("FNV_USER_DIR",dir,1);
    setenv("FNV_HEADLESS","1",1);setenv("FNV_SCRIPT_EXT","0",1);
    setenv("FNV_STEAM_DISABLE","1",1);setenv("FNV_NO_TICKFIX","1",1);
    char *args[]={(char *)"fo3-host-test",path,NULL};
    int rc=fnv_run_game(2,args);
    printf("Native host fixture: %u/%d groups; failure=%s; host=%d\n",fo3_host_fixture_passed(),FO3_FIXTURE_CHECKS,fo3_host_fixture_failure(),rc);
    unlink(path);rmdir(dir);
    return rc||!fo3_host_fixture_result()?1:0;
}
