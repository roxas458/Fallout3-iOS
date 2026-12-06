#import "NativePerformance.h"
#include "PerformancePolicy.h"
#include "RenderTelemetry.h"
#include <mach/mach.h>
#include <mach/task_info.h>
#include <os/proc.h>
#import <QuartzCore/QuartzCore.h>
@interface FO3NativePerformance ()
@property(nonatomic,readwrite) NSUInteger memoryWarnings;
@property(nonatomic,assign) uint64_t peakFootprint,peakMetal,lastPresented;
@property(nonatomic,assign) CFTimeInterval lastTime;
@property(nonatomic,assign) double recentFPS;
@property(nonatomic,assign) BOOL hasFPS;
@end
@implementation FO3NativePerformance
- (void)updatePressure{
    NSProcessInfo *p=NSProcessInfo.processInfo;
    // Keep memory-warning cap for this launch rather than oscillate under pressure.
    fo3_set_runtime_pressure((unsigned)p.thermalState,p.lowPowerModeEnabled,self.memoryWarnings>0);
}
- (void)memoryWarning{self.memoryWarnings++;[self updatePressure];}
- (NSDictionary *)sampleWithDevice:(id<MTLDevice>)device requestedFPS:(unsigned)fps{
    [self updatePressure];
    NSProcessInfo *p=NSProcessInfo.processInfo;
    task_vm_info_data_t vm={0};mach_msg_type_number_t n=TASK_VM_INFO_COUNT;
    BOOL valid=task_info(mach_task_self(),TASK_VM_INFO,(task_info_t)&vm,&n)==KERN_SUCCESS&&n>=TASK_VM_INFO_REV1_COUNT;
    uint64_t metal=device.currentAllocatedSize;
    if(valid)self.peakFootprint=MAX(self.peakFootprint,vm.phys_footprint);
    self.peakMetal=MAX(self.peakMetal,metal);
    FO3RenderStats stats=fo3_render_stats();
    CFTimeInterval now=CACurrentMediaTime();
    if(self.lastTime>0&&now-self.lastTime>=0.5){
        self.recentFPS=(double)(stats.presented-self.lastPresented)/(now-self.lastTime);
        self.hasFPS=YES;
    }
    if(!self.lastTime||now-self.lastTime>=0.5){self.lastTime=now;self.lastPresented=stats.presented;}
    NSArray *thermal=@[@"nominal",@"fair",@"serious",@"critical"];
    NSUInteger t=(NSUInteger)p.thermalState;
    NSMutableDictionary *r=[@{@"memoryWarnings":@(self.memoryWarnings),@"thermal":t<thermal.count?thermal[t]:@"unknown",@"lowPower":@(p.lowPowerModeEnabled),@"requestedFPS":@(fps),@"effectiveFPSLimit":@(fo3_runtime_fps(fps)),@"availableProcessBytes":@(os_proc_available_memory()),@"physicalMemoryBytes":@(p.physicalMemory),@"metalAllocatedBytes":@(metal),@"peakSampledMetalBytes":@(self.peakMetal),@"peakSampledFootprintBytes":@(self.peakFootprint),@"peakBCScratchBytes":@(stats.peak_bc_scratch),@"gpuTimingSamples":@(stats.gpu_timing_count),@"totalGPUTimeNs":@(stats.gpu_time_ns),@"presentedFrames":@(stats.presented)} mutableCopy];
    if(valid){r[@"processFootprintBytes"]=@(vm.phys_footprint);r[@"virtualBytes"]=@(vm.virtual_size);}
    if(self.hasFPS)r[@"recentPresentedFPS"]=@(self.recentFPS);
    if(stats.gpu_timing_count)r[@"meanGPUFrameMs"]=@((double)stats.gpu_time_ns/stats.gpu_timing_count/1e6);
    return r;
}
@end
