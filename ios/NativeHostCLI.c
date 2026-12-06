#include "HostFixture.h"
#include "PEImage.h"
#include "BootAudit.h"
#include "InputFixture.h"
#include "AudioFixture.h"
#include "CrashJournal.h"
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <sys/stat.h>
#include <string.h>
extern void host_path(const char *,char *,size_t);
extern int fnv_run_game(int argc,char **argv);
int main(int argc,char **argv){
    int trap_test=argc==2&&!strcmp(argv[1],"--trap-test");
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
    char resolved[1024],profile[512],save[512];
    snprintf(profile,sizeof profile,"%s/profile",dir);snprintf(save,sizeof save,"%s/saves",dir);
    setenv("FNV_PROFILE_INI_DIR",profile,1);setenv("FNV_SAVES_DIR",save,1);
    struct stat expected,actual;
    host_path("fallout3.EXE",resolved,sizeof resolved);
    if(stat(path,&expected)||stat(resolved,&actual)||expected.st_ino!=actual.st_ino||expected.st_dev!=actual.st_dev){fprintf(stderr,"Relative path resolution failed\n");unlink(path);rmdir(dir);return 2;}
    host_path("C:\\Games\\Fallout3\\UserDocuments\\My Games\\Fallout3\\Fallout.ini",resolved,sizeof resolved);
    char wanted[1024];snprintf(wanted,sizeof wanted,"%s/Fallout.ini",profile);
    if(strcmp(resolved,wanted)){fprintf(stderr,"INI redirect failed\n");unlink(path);rmdir(dir);return 2;}
    host_path("UserDocuments\\My Games\\Fallout3\\Saves\\test.fos",resolved,sizeof resolved);
    snprintf(wanted,sizeof wanted,"%s/test.fos",save);
    if(strcmp(resolved,wanted)){fprintf(stderr,"Save redirect failed\n");unlink(path);rmdir(dir);return 2;}
    printf("Win32 path fixture: 3/3 passed\n");
    char journal[512];snprintf(journal,sizeof journal,"%s/Trap.log",dir);
    if(!fo3_crash_open(journal)){unlink(path);rmdir(dir);return 2;}
    if(trap_test)setenv("FO3_TRAP_FIXTURE","1",1);else unsetenv("FO3_TRAP_FIXTURE");
    char *args[]={(char *)"fo3-host-test",path,NULL};
    int rc=fnv_run_game(2,args);
    if(trap_test){
        FILE *log=fopen(journal,"r");char line[320]={0};
        if(log){(void)fgets(line,sizeof line,log);fclose(log);}
        int ok=rc==3&&fo3_crash_count()==1&&strstr(line,"code=8")&&strstr(line,"com!FO3MissingFixture");
        printf("Native missing-import trap fixture: %s\n",ok?"PASS":"FAIL");
        unlink(journal);unlink(path);rmdir(dir);return ok?0:1;
    }
    printf("Native host fixture: %u/%d groups; failure=%s; host=%d\n",fo3_host_fixture_passed(),FO3_FIXTURE_CHECKS,fo3_host_fixture_failure(),rc);
    printf("Native input fixture: %d/6; failure=%s\n",fo3_host_fixture_input_result(),fo3_input_fixture_failure());
    printf("Native audio fixture: %d/%d; failure=%s\n",fo3_host_fixture_audio_result(),FO3_AUDIO_CHECKS,fo3_audio_fixture_failure());
    unlink(journal);unlink(path);rmdir(dir);
    return rc||!fo3_host_fixture_result()||fo3_host_fixture_input_result()!=6||fo3_host_fixture_audio_result()!=FO3_AUDIO_CHECKS?1:0;
}
