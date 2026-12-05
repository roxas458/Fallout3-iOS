#include "RuntimeProbe.h"
#include "rt.h"
#include "host/host.h"
#include "FNVGuestMemory.h"
#include <setjmp.h>
#include <stdio.h>
#include <stdlib.h>
#include <errno.h>
#include <sys/mman.h>
#include <mach/mach_time.h>

#ifdef RT_FIXED_MEM
#error The iOS runtime requires a relocatable guest mapping
#endif
#if !defined(__aarch64__)
#error The device runtime probe requires ARM64
#endif

uint8_t *MEM;
int64_t rt_budget = INT64_MAX;
static _Thread_local jmp_buf *trap_guard;
static _Thread_local int trap_kind;
static _Thread_local uint32_t trap_address;

void rt_trap(CPU *cpu, int code, uint32_t address) {
    (void)cpu;
    trap_kind = code;
    trap_address = address;
    if (trap_guard) longjmp(*trap_guard, 1);
    abort();
}

// Native compiled fixture with guest register and memory operations.
static void guest_add(CPU *c) {
    const uint32_t value = REG(c, R_EAX) + REG(c, R_ECX);
    STM(0x00200000u, value, 4);
    SETREG(c, R_EAX, (uint32_t)LDM(0x00200000u, 4));
}
static void guest_float(CPU *c) {
    const double result = FG(FP(1.25, 10), 10) + FG(FP(2.5, 10), 10);
    STMW(0x00200010u, FP(result, 10), 10);
    SETREG(c, R_EAX, FG(LDMW(0x00200010u, 10), 10) == 3.75 ? 1u : 0u);
}

// Sorted fixture table uses the same ABI as generated translation units.
const uint32_t rt_fn_addr[] = {0x00401000u, 0x02001000u};
const GuestFn rt_fn_ptr[] = {guest_add, guest_float};
const int rt_fn_count = 2;

static int expect_trap(CPU *cpu, uint32_t address) {
    jmp_buf guard;
    trap_guard = &guard;
    trap_kind = 0;
    trap_address = 0;
    if (!setjmp(guard)) {
        rt_call(cpu, address);
        trap_guard = NULL;
        return 0;
    }
    trap_guard = NULL;
    return trap_kind == TRAP_NOFN && trap_address == address;
}

int fo3_runtime_probe(char *message, size_t capacity) {
    // The production heap keeps global state, so this diagnostic may only run once.
    static int ran;
    if (ran) { snprintf(message, capacity, "Runtime probe already executed"); return 0; }
    ran = 1;
    const size_t span = (size_t)1 << 32;
    void *mapping = fnv_reserve_guest();
    if (mapping == MAP_FAILED) {
        snprintf(message, capacity, "Guest VM reservation failed (errno %d)", errno);
        return 0;
    }
    MEM = mapping;
    CPU cpu = {0};
    unsigned passed = 0;
    double dispatchMs=0;
    const char *failure = NULL;
#define CHECK(expr, name) do { if (!(expr)) { failure = name; goto done; } ++passed; } while (0)
    // Only touch a few pages: virtual reservation is not a physical 4 GiB allocation.
    STM(0x10000u, 0x12345678u, 4);
    STM(0xfffffffcu, 0xaabbccddu, 4);
    CHECK(LDM(0x10000u, 4) == 0x12345678u && LDM(0xfffffffcu, 4) == 0xaabbccddu, "32-bit address boundaries");
    SETREG(&cpu, R_EAX, 19);
    SETREG(&cpu, R_ECX, 23);
    rt_call(&cpu, rt_fn_addr[0]);
    CHECK(REG(&cpu, R_EAX) == 42 && LDM(0x00200000u, 4) == 42, "Native dispatch");
    rt_call(&cpu, rt_fn_addr[1]);
    CHECK(REG(&cpu, R_EAX) == 1, "x87 conversion and high-address dispatch");
    SETREG(&cpu, R_EAX, 0);
    rt_cpuid(&cpu);
    CHECK(REG(&cpu, R_EAX) == 1 && REG(&cpu, 12) == 0x756e6547u, "CPUID shim");
    uint64_t before = rt_rdtsc();
    CHECK(rt_rdtsc() >= before, "Native monotonic counter");
    uint32_t p = gmalloc(32);
    CHECK(p != 0 && gsize(p) == 32, "Guest heap allocation");
    STM(p, 0xfeed1234u, 4);
    p = grealloc(p, 4096);
    CHECK(p != 0 && gsize(p) == 4096 && LDM(p, 4) == 0xfeed1234u, "Guest heap reallocation");
    gfree(p);
    uint64_t start=mach_absolute_time();
    for(unsigned i=0;i<100000;i++) rt_call(&cpu,rt_fn_addr[0]);
    mach_timebase_info_data_t tb;
    if(mach_timebase_info(&tb)==KERN_SUCCESS && tb.denom) dispatchMs=(mach_absolute_time()-start)*(double)tb.numer/tb.denom/1e6;
    CHECK(expect_trap(&cpu, 0x03000000u), "Uncompiled address trap");
    CHECK(expect_trap(&cpu, IMPORT_THUNK_BASE), "Unbound import trap");
done:
    MEM = NULL;
    if (munmap(mapping, span) != 0 && !failure) failure = "Guest VM release";
    if (failure) snprintf(message, capacity, "Runtime probe failed: %s (%u/9)", failure, passed);
    else snprintf(message, capacity, "ARM64 runtime: %u/9; 100k fixture calls %.2f ms", passed, dispatchMs);
    return failure == NULL;
#undef CHECK
}
