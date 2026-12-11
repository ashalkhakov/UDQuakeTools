//
//  UDKillTask.m (POSIX)
//  udscript-dap
//

#import "../UDKillTask.h"

#include <signal.h>

@implementation NSTask (UDKillTask)

- (void)ud_kill {
    kill(self.processIdentifier, SIGKILL);
}

@end
