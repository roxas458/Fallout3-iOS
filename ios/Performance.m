#import "Performance.h"
#include <mach/mach.h>
#include <mach/task_info.h>
#include <os/proc.h>

@implementation FO3Performance
- (NSDictionary *)reportForDevice:(NSString *)device scale:(double)scale metalBytes:(uint64_t)metalBytes {
    task_vm_info_data_t vm={0};
    mach_msg_type_number_t count=TASK_VM_INFO_COUNT;
    kern_return_t result=task_info(mach_task_self(),TASK_VM_INFO,(task_info_t)&vm,&count);
    NSProcessInfo *p=NSProcessInfo.processInfo;
    NSArray *thermal=@[@"nominal",@"fair",@"serious",@"critical"];
    NSUInteger t=(NSUInteger)p.thermalState;
    NSMutableDictionary *report=[@{
        @"version":@"0.8.0",@"syntheticOnly":@YES,@"gameExecuted":@NO,
        @"device":device?:@"unknown",@"os":p.operatingSystemVersionString,
        @"physicalMemoryBytes":@(p.physicalMemory),@"availableProcessMemoryBytes":@(os_proc_available_memory()),
        @"metalAllocatedBytes":@(metalBytes),@"thermalState":t<thermal.count?thermal[t]:@"unknown",
        @"lowPowerMode":@(p.lowPowerModeEnabled),@"runtimeProbeMs":@(self.runtimeMs),
        @"graphicsInitMs":@(self.graphicsInitMs),@"completedProbeFrames":@(self.completedFrames),
        @"memoryWarnings":@(self.memoryWarnings),@"drawableScale":@(scale),
        @"graphicsResult":self.graphicsResult?:@"not completed"
    } mutableCopy];
    if(self.completedFrames)report[@"lastCommandCompletionMs"]=@(self.lastFrameMs);
    if(result==KERN_SUCCESS && count>=TASK_VM_INFO_REV1_COUNT){
        report[@"processFootprintBytes"]=@(vm.phys_footprint);
        report[@"virtualBytes"]=@(vm.virtual_size);
    }
    return report;
}
- (NSString *)summaryForDevice:(NSString *)device scale:(double)scale metalBytes:(uint64_t)metalBytes {
    NSDictionary *r=[self reportForDevice:device scale:scale metalBytes:metalBytes];
    NSString *footprint=r[@"processFootprintBytes"]?[NSString stringWithFormat:@"%.1f MiB",[r[@"processFootprintBytes"] doubleValue]/1048576.0]:@"unavailable";
    NSString *frame=self.completedFrames?[NSString stringWithFormat:@"%.2f ms",self.lastFrameMs]:@"not completed";
    return [NSString stringWithFormat:@"Diagnostic workload only\n%@\nProcess footprint: %@\nAvailable process memory: %.1f MiB\nMetal allocations: %.1f MiB\nThermal: %@ • Low power: %@\nRuntime probe: %.2f ms\nPipeline init: %.2f ms\nLast command completion: %@\nMemory warnings: %lu\nDrawable scale: %.2fx",
        r[@"device"],footprint,[r[@"availableProcessMemoryBytes"] doubleValue]/1048576.0,metalBytes/1048576.0,
        r[@"thermalState"],[r[@"lowPowerMode"] boolValue]?@"on":@"off",self.runtimeMs,self.graphicsInitMs,frame,
        (unsigned long)self.memoryWarnings,scale];
}
@end
