#pragma once
#include <stddef.h>
#include <stdint.h>

typedef struct {
    uint32_t base, entry, image_size, sections, imports, libraries;
    uint32_t has_tls, has_delay_imports;
} FO3PEInfo;
typedef void (*FO3ImportVisitor)(void *context,const char *dll,const char *name,uint16_t ordinal);
// Maps PE32 sections into an RW data-only image. No x86 execution, binding or JIT.
int fo3_pe_inspect(const uint8_t *file,size_t length,FO3PEInfo *info,
                   FO3ImportVisitor visitor,void *context,char *error,size_t error_size);
