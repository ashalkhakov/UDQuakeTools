/*---------------------------------------------------------------------------------------------
 *  UQRunning.m
 *--------------------------------------------------------------------------------------------*/

#import "UQRunning.h"
#import "UDGameWorkspace.h"

@implementation UQBuildSystem

+ (BOOL)buildsProject:(UDProject *)project {
    return [UDGameWorkspace settingsInFolder:project.folderURL.path error:NULL] != nil;
}

+ (NSString *)name {
    return @"Quarry";
}

/// The game the workspace names, run from the project's folder (where the
/// debugger finds the .qworkspace), under the scripts' debugger; nothing built.
- (NSDictionary *)inferredSettings {
    NSDictionary *settings = [UDGameWorkspace settingsInFolder:self.project.folderURL.path error:NULL];
    NSString *game = [settings[@"gameExecutable"] isKindOfClass:[NSString class]] ? settings[@"gameExecutable"] : nil;
    NSMutableDictionary *inferred = [@{ @"debugger": [UQScriptDebugger name] } mutableCopy];
    if (game.length) {
        NSString *arguments = [settings[@"gameArguments"] isKindOfClass:[NSString class]] ? settings[@"gameArguments"] : @"";
        inferred[@"run"] = @{ @"program": game, @"arguments": arguments, @"directory": self.project.folderURL.path };
    }
    return inferred;
}

- (NSString *)product {
    return self.inferredSettings[@"run"][@"program"];
}

@end

@implementation UQScriptDebugger

+ (NSString *)name {
    return @"udscript";
}

+ (NSString *)displayName {
    return @"idScript (udscript-dap)";
}

/// udscript-dap, beside the extension's binary ($UD_SCRIPT_DAP, a test's).
+ (NSArray<NSString *> *)adapterCommand {
    NSString *tool = NSProcessInfo.processInfo.environment[@"UD_SCRIPT_DAP"]
        ?: [[NSBundle bundleForClass:[UQScriptDebugger class]] pathForAuxiliaryExecutable:@"udscript-dap"];
    return tool ? @[ tool ] : nil;
}

+ (NSArray<NSString *> *)adapterCommandWithExecutable:(NSString *)executable {
    return @[ executable ];
}

+ (BOOL)isAdapterCommand:(NSArray<NSString *> *)command {
    return [[command.firstObject lastPathComponent] hasPrefix:@"udscript-dap"];
}

/// The game started with the script debugger on (as Quarry's Run): its
/// program and arguments, and the workspace's settings (its paths), from
/// the .qworkspace of the project's folder, the run's directory; with what
/// the workspace keeps for the adapter (its "Debugger" tool's settings).
+ (NSDictionary *)launchArgumentsForProgram:(NSString *)program arguments:(NSArray<NSString *> *)arguments
                                  directory:(NSString *)directory
                                environment:(NSDictionary<NSString *, NSString *> *)environment {
    NSMutableDictionary *launch = [NSMutableDictionary dictionary];
    UDGameWorkspace *workspace = [UDGameWorkspace workspaceInFolder:directory error:NULL];
    NSDictionary *debugger = [workspace settingsForTool:@"Debugger"];
    if ([debugger isKindOfClass:[NSDictionary class]]) [launch addEntriesFromDictionary:debugger];
    // with the folder a mod's profile file is relative to
    if (workspace) launch[@"settings"] = workspace.dictionaryRepresentationForTools;
    launch[@"program"] = program;
    launch[@"args"] = arguments ?: @[];
    return launch;
}

@end
