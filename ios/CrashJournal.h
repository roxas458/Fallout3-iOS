#pragma once
#include <stdint.h>
// One append-only diagnostic file per host process. Initialize before starting guest threads.
int fo3_crash_open(const char *path);
void fo3_crash_trap(int code,uint32_t address,uint32_t eip,const char *dll,const char *name);
void fo3_crash_exit(uint32_t code);
unsigned fo3_crash_count(void);
// Previous launch classification. A nonterminal stage is not proof of a crash.
int fo3_recovery_recommended(const char *stage);
