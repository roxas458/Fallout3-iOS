#pragma once
#include <stddef.h>
#include <stdint.h>
#define FO3_FIXTURE_SIZE 4096
#define FO3_FIXTURE_CHECKS 7
void fo3_host_fixture_bytes(uint8_t out[FO3_FIXTURE_SIZE]);
int fo3_host_fixture_result(void);
unsigned fo3_host_fixture_passed(void);
const char *fo3_host_fixture_failure(void);
