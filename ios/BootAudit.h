#pragma once
#include "PEImage.h"
typedef struct {
    FO3PEInfo pe;
    unsigned resolved, missing;
    char first_missing[192];
} FO3BootAudit;
int fo3_boot_audit(const uint8_t *bytes,size_t size,FO3BootAudit *audit,char *error,size_t error_size);
