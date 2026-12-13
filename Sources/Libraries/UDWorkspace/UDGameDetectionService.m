/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDGameDetectionService.m — Service for auto-detecting the active game profile.
 */

#import "UDGameDetectionService.h"
#import "UDGameProfile.h"
#import "UDArchiveEntry.h"

@implementation UDGameDetectionService

/// The built-in profiles that answer YES to @a test with @a argument, in
/// their order.
- (NSArray<UDGameProfile *> *)_profiles:(NSArray<UDGameProfile *> *)profiles answeringYesTo:(SEL)test with:(id)argument {
    NSMutableArray<UDGameProfile *> *found = [NSMutableArray array];
    for (UDGameProfile *profile in profiles) {
        if (((BOOL (*)(id, SEL, id))[profile methodForSelector:test])(profile, test, argument)) [found addObject:profile];
    }
    return found;
}

/// The profile whose paks a pak at @a url is, by its folder and its name,
/// as the built-in profiles say; nil when they do not tell.
- (nullable UDGameProfile *)_profileOfPakAtURL:(NSURL *)url {
    NSArray<UDGameProfile *> *profiles = [UDGameProfile builtInProfiles];
    NSString *folder = url.path.stringByDeletingLastPathComponent.lastPathComponent;
    NSString *extension = url.pathExtension;
    // 1. its folder, one of a game's own; of two games' (base), the one of its extension
    NSArray<UDGameProfile *> *byFolder = [self _profiles:profiles answeringYesTo:@selector(hasGameFolderNamed:) with:folder];
    if (byFolder.count > 0) {
        return [self _profiles:byFolder answeringYesTo:@selector(hasPakExtension:) with:extension].firstObject ?: byFolder.firstObject;
    }
    // 2. its extension: the game whose paks are named as it is, else the
    // one game of that extension whose paks are named anyhow
    NSArray<UDGameProfile *> *byExtension = [self _profiles:profiles answeringYesTo:@selector(hasPakExtension:) with:extension];
    UDGameProfile *named = [self _profiles:byExtension answeringYesTo:@selector(namesPak:) with:url.lastPathComponent].firstObject;
    if (named) return named;
    NSMutableArray<UDGameProfile *> *anyhow = [NSMutableArray array];
    for (UDGameProfile *profile in byExtension) {
        if (!profile.hasPakPrefixes) [anyhow addObject:profile];
    }
    return anyhow.count == 1 ? anyhow.firstObject : nil;
}

/// The profile whose files most of @a entries are (the first of those that
/// tie), or nil when none's are.
- (nullable UDGameProfile *)_profileOfEntries:(NSArray<UDArchiveEntry *> *)entries {
    UDGameProfile *best = nil;
    NSUInteger bestCount = 0;
    for (UDGameProfile *profile in [UDGameProfile builtInProfiles]) {
        NSUInteger count = 0;
        for (UDArchiveEntry *entry in entries) {
            if ([profile marksPath:entry.path]) count++;
        }
        if (count > bestCount) {
            best = profile;
            bestCount = count;
        }
    }
    return best;
}

- (UDGame *)detectGameForURL:(nullable NSURL *)url
                     entries:(NSArray<UDArchiveEntry *> *)entries
             codecIdentifier:(nullable NSString *)formatIdentifier {
    UDGameProfile *profile = url ? [self _profileOfPakAtURL:url] : nil;
    // 3. its archive format, one game's alone; else what is in it
    if (profile == nil && formatIdentifier.length > 0) {
        profile = [self _profiles:[UDGameProfile builtInProfiles] answeringYesTo:@selector(isPakFormat:) with:formatIdentifier].firstObject;
    }
    if (profile == nil) profile = [self _profileOfEntries:entries];
    // a pak nothing tells of: Quake's, the first
    return [UDGame gameWithType:profile ? profile.engine : UDGameTypeQuake1];
}

@end
