#include "PerformancePolicy.h"
#include <stdatomic.h>
static _Atomic unsigned pressure;
FO3QualityProfile fo3_quality_profile(unsigned i){
    static const FO3QualityProfile profiles[]={{854,480,24},{960,540,30},{1280,720,30}};
    return profiles[i<3?i:1];
}
unsigned fo3_policy_fps(unsigned requested,unsigned thermal,int low_power,int memory_pressure){
    unsigned limit=requested?requested:30;
    if(low_power&&limit>24)limit=24;
    if((thermal>=2||memory_pressure)&&limit>20)limit=20;
    if(thermal>=3&&limit>15)limit=15;
    return limit;
}
void fo3_set_runtime_pressure(unsigned thermal,int low_power,int memory_pressure){
    atomic_store_explicit(&pressure,(thermal>3?3:thermal)|(low_power?4u:0)|(memory_pressure?8u:0),memory_order_relaxed);
}
unsigned fo3_runtime_fps(unsigned requested){
    unsigned state=atomic_load_explicit(&pressure,memory_order_relaxed);
    return fo3_policy_fps(requested,state&3,!!(state&4),!!(state&8));
}
