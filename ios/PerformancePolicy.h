#pragma once
#include <stdint.h>
typedef struct {unsigned width,height,fps;} FO3QualityProfile;
// Selection only before boot. Invalid selection falls back to Balanced.
FO3QualityProfile fo3_quality_profile(unsigned index);
// Thermal ordinal matches NSProcessInfoThermalState (0..3).
unsigned fo3_policy_fps(unsigned requested,unsigned thermal,int low_power,int memory_pressure);
void fo3_set_runtime_pressure(unsigned thermal,int low_power,int memory_pressure);
unsigned fo3_runtime_fps(unsigned requested);
