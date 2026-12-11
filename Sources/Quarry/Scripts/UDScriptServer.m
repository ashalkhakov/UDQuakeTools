#import "UDScriptServer.h"
#import "UDGameWorkspace.h"
#import <LSPKit/LSPKit.h>
#import <UDCodeKit/UDPaths.h>

@implementation UDScriptServer

static NSMapTable<UDGameWorkspace *, LSPClient *> *UDClients(void) {
    static NSMapTable *clients = nil;
    if (clients == nil) clients = [NSMapTable strongToStrongObjectsMapTable];
    return clients;
}

+ (LSPClient *)clientForWorkspace:(UDGameWorkspace *)workspace {
    LSPClient *client = [UDClients() objectForKey:workspace];
    if (client != nil) return client;

    // $UD_SCRIPT_LSP, for the tests, whose main bundle is not the app.
    NSString *tool = NSProcessInfo.processInfo.environment[@"UD_SCRIPT_LSP"]
        ?: [[NSBundle mainBundle] pathForAuxiliaryExecutable:@"udscript-lsp"];
    if (tool == nil) return nil;
    // the program as the system has it (on Windows udscript-lsp.exe)
    tool = UDExecutableAtPath(tool) ?: tool;
    // its settings, with the folder a mod's profile file is relative to
    NSMutableDictionary *dictionary = [workspace.dictionaryRepresentation mutableCopy];
    if (workspace.profileFolder) dictionary[@"profileFolder"] = workspace.profileFolder;
    NSData *settings = [NSJSONSerialization dataWithJSONObject:dictionary options:0 error:NULL];
    if (settings == nil) return nil;
    client = [[LSPClient alloc] initWithPath:tool
                                   arguments:@[ @"--settings", [[NSString alloc] initWithData:settings encoding:NSUTF8StringEncoding] ]
                        currentDirectoryPath:nil
                                  languageID:@"idscript"];
    [UDClients() setObject:client forKey:workspace];
    return client;
}

+ (void)stopForWorkspace:(UDGameWorkspace *)workspace {
    LSPClient *client = [UDClients() objectForKey:workspace];
    [UDClients() removeObjectForKey:workspace];
    [client terminate];
}

+ (void)workspace:(UDGameWorkspace *)workspace didWriteFileAtPath:(NSString *)path {
    LSPClient *client = [UDClients() objectForKey:workspace];
    if (client == nil) return;
    [client sendNotification:@"workspace/didChangeWatchedFiles"
                      params:@{ @"changes": @[ @{ @"uri": [self URLForPath:path].absoluteString, @"type": @2 } ] }];
}

// quarry:/file/<path>, as udscript-lsp (and UDCode's UDQuakeTools
// extension) names a file in the file system.
+ (NSURL *)URLForPath:(NSString *)path {
    NSString *escaped = [path stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]];
    return [NSURL URLWithString:[@"quarry:/file/" stringByAppendingString:escaped]];
}

+ (NSString *)pathForURL:(NSURL *)url {
    if (![url.scheme.lowercaseString isEqualToString:@"quarry"] || ![url.path hasPrefix:@"/file/"]) return nil;
    NSString *path = [url.path substringFromIndex:@"/file/".length];
    return path.length > 0 ? path : nil;
}

@end
