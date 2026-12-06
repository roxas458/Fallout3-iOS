#include "PerformancePolicy.h"
#include <stdio.h>
int main(void){
    FO3QualityProfile q=fo3_quality_profile(0),b=fo3_quality_profile(1),h=fo3_quality_profile(2),invalid=fo3_quality_profile(99);
    if(q.width!=854||q.height!=480||q.fps!=24||b.width!=960||b.height!=540||b.fps!=30||h.width!=1280||h.height!=720||h.fps!=30||invalid.width!=b.width)return 1;
    if(fo3_policy_fps(30,0,0,0)!=30||fo3_policy_fps(30,1,1,0)!=24||fo3_policy_fps(30,2,0,0)!=20||fo3_policy_fps(30,3,1,1)!=15||fo3_policy_fps(24,0,0,1)!=20||fo3_policy_fps(15,0,0,0)!=15||fo3_policy_fps(0,0,0,0)!=30)return 1;
    fo3_set_runtime_pressure(3,0,0);if(fo3_runtime_fps(30)!=15)return 1;
    fo3_set_runtime_pressure(0,0,0);if(fo3_runtime_fps(30)!=30)return 1;
    puts("Performance policy: 3 profiles, default, 7 limits and atomic pressure transitions passed");return 0;
}
