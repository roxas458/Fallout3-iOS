#pragma once
#include <stddef.h>
#include <stdint.h>
#define FO3_FIXTURE_SIZE 4096
#define FO3_FIXTURE_CHECKS 7
void fo3_host_fixture_bytes(uint8_t out[FO3_FIXTURE_SIZE]);
int fo3_host_fixture_result(void);
unsigned fo3_host_fixture_passed(void);
const char *fo3_host_fixture_failure(void);

int fo3_host_fixture_render_result(void); // -1 not requested, 0 failed, 1 passed

int fo3_host_fixture_input_result(void);

int fo3_host_fixture_audio_result(void);
