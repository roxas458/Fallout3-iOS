#include "rt.h"
void fo3_synthetic_entry(CPU *);
void fo3_synthetic_second(CPU *);
const uint32_t rt_fn_addr[]={0x401000u,0x401020u};
const GuestFn rt_fn_ptr[]={fo3_synthetic_entry,fo3_synthetic_second};
const int rt_fn_count=2;
