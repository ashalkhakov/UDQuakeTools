/*
 * udscript-lsp — the language server for a mod's scripts.
 *
 * Usage:
 *   udscript-lsp [--language rtcw|efx|extdata|icarus] [--settings <json>]
 *
 * --language rtcw serves Return to Castle Wolfenstein's .ai and .script
 * (UDWolfScriptLanguageServer), --language efx Jedi Academy's effect files
 * (UDEffectLanguageServer), --language extdata its ext_data and siege files
 * (UDExtDataLanguageServer), --language icarus its ICARUS scripts
 * (UDIcarusLanguageServer); without it, idScript (UDScriptLanguageServer).
 * --settings is a workspace's settings, as its file holds them (fs_basepath,
 * fs_game, ...): the scripts are that workspace's file system's. Without it,
 * the workspace of the .qworkspace in the folder "initialize" names (UDCode's
 * project's), or, with none, only the open documents'. Messages come on stdin and responses go to
 * stdout, as LSP's base protocol frames them; what goes wrong goes to stderr.
 */

#import <Foundation/Foundation.h>

#import "UDScriptLanguageServer.h"
#import "UDWolfScriptLanguageServer.h"
#import "UDEffectLanguageServer.h"
#import "UDExtDataLanguageServer.h"
#import "UDIcarusLanguageServer.h"
#import "UDGameWorkspace.h"
#import "UDStandardStreams.h"

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        UDStandardStreamsForMessages();
        UDGameWorkspace *workspace = nil;
        const char *language = NULL;
        for (int i = 1; i < argc; i++) {
            if (strcmp(argv[i], "--language") == 0 && i + 1 < argc
                && (strcmp(argv[i + 1], "rtcw") == 0 || strcmp(argv[i + 1], "efx") == 0
                    || strcmp(argv[i + 1], "extdata") == 0 || strcmp(argv[i + 1], "icarus") == 0)) {
                language = argv[++i];
            } else if (strcmp(argv[i], "--settings") == 0 && i + 1 < argc) {
                NSData *json = [@(argv[++i]) dataUsingEncoding:NSUTF8StringEncoding];
                NSDictionary *settings = [NSJSONSerialization JSONObjectWithData:json options:0 error:NULL];
                if (![settings isKindOfClass:[NSDictionary class]]) {
                    fprintf(stderr, "udscript-lsp: --settings is no JSON object\n");
                    return 2;
                }
                workspace = [[UDGameWorkspace alloc] initWithDictionary:settings rootDirectory:settings[@"fs_basepath"] ?: @""];
            } else {
                fprintf(stderr, "Usage: udscript-lsp [--language rtcw|efx|extdata|icarus] [--settings <json>]\n");
                return 2;
            }
        }
        NSError *error = nil;
        if (workspace != nil && ![workspace startup:&error]) {
            fprintf(stderr, "udscript-lsp: the workspace does not start: %s\n", error.localizedDescription.UTF8String ?: "");
            workspace = nil;
        }

        UDGameLanguageServer *server;
        if (language && strcmp(language, "rtcw") == 0) {
            server = [[UDWolfScriptLanguageServer alloc] initWithFileSystem:workspace.fileSystem];
        } else if (language && strcmp(language, "efx") == 0) {
            server = [[UDEffectLanguageServer alloc] initWithFileSystem:workspace.fileSystem];
        } else if (language && strcmp(language, "extdata") == 0) {
            server = [[UDExtDataLanguageServer alloc] initWithFileSystem:workspace.fileSystem];
        } else if (language && strcmp(language, "icarus") == 0) {
            server = [[UDIcarusLanguageServer alloc] initWithFileSystem:workspace.fileSystem];
        } else {
            server = [[UDScriptLanguageServer alloc] initWithFileSystem:workspace.fileSystem];
        }
        __block UDGameWorkspace *projects = nil;
        server.fileSystemOfFolder = ^idFileSystem *(NSString *folder) {
            NSArray *names = [[[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder error:NULL]
                                 sortedArrayUsingSelector:@selector(compare:)];
            for (NSString *name in names) {
                if (![name.pathExtension isEqualToString:@"qworkspace"]) continue;
                NSData *json = [NSData dataWithContentsOfFile:[folder stringByAppendingPathComponent:name]];
                NSDictionary *settings = json ? [NSJSONSerialization JSONObjectWithData:json options:0 error:NULL] : nil;
                if (![settings isKindOfClass:[NSDictionary class]]) break;
                NSMutableDictionary *withFolder = [settings mutableCopy];
                withFolder[@"profileFolder"] = folder;     // a mod's profile file's
                projects = [[UDGameWorkspace alloc] initWithDictionary:withFolder rootDirectory:settings[@"fs_basepath"] ?: @""];
                NSError *failure = nil;
                if (![projects startup:&failure]) {
                    fprintf(stderr, "udscript-lsp: %s does not start: %s\n", name.UTF8String, failure.localizedDescription.UTF8String ?: "");
                    projects = nil;
                }
                break;
            }
            return projects.fileSystem;
        };
        [server.connection runWithInput:stdin output:stdout];
        [workspace shutdown];
        [projects shutdown];
        return server.shutDown ? 0 : 1;
    }
}
