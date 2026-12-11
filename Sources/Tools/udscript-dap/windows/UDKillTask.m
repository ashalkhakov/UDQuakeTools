//
//  UDKillTask.m (Windows)
//  udscript-dap
//

#import "../UDKillTask.h"

@implementation NSTask (UDKillTask)

- (void)ud_kill {
    // TerminateProcess, which no process can refuse
    [self terminate];
}

@end
