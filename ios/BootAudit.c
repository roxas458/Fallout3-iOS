#include "BootAudit.h"
#include "host.h"
#include <stdio.h>
#include <string.h>
static void visit(void *ctx,const char *dll,const char *name,uint16_t ordinal){
    FO3BootAudit *a=ctx;
    char ord[16];if(!name){snprintf(ord,sizeof ord,"#%u",ordinal);name=ord;}
    if(host_find_shim(dll,name))++a->resolved;
    else {
        if(!a->missing)snprintf(a->first_missing,sizeof a->first_missing,"%s!%s",dll,name);
        ++a->missing;
    }
}
int fo3_boot_audit(const uint8_t *bytes,size_t size,FO3BootAudit *a,char *error,size_t n){
    if(!a)return 0;
    memset(a,0,sizeof *a);
    if(!fo3_pe_inspect(bytes,size,&a->pe,visit,a,error,n))return 0;
    if(a->pe.imports>=MAX_IMPORTS){if(error&&n)snprintf(error,n,"Static imports exceed host table capacity");return 0;}
    return a->resolved+a->missing==a->pe.imports;
}
