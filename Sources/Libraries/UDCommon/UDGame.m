/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDGame.m — Domain model representing a game profile.
 */

#import "UDGame.h"

@implementation UDGame

@synthesize type = _type;
@synthesize displayName = _displayName;
@synthesize identifier = _identifier;
@synthesize defaultGameDirectory = _defaultGameDirectory;
@synthesize pakFileExtension = _pakFileExtension;

- (instancetype)initWithType:(UDGameType)type
                 displayName:(NSString *)displayName
                  identifier:(NSString *)identifier
        defaultGameDirectory:(NSString *)defaultGameDirectory
            pakFileExtension:(NSString *)pakFileExtension {
    self = [super init];
    if (self) {
        _type = type;
        _displayName = [displayName copy];
        _identifier = [identifier copy];
        _defaultGameDirectory = [defaultGameDirectory copy];
        _pakFileExtension = [pakFileExtension copy];
    }
    return self;
}

- (instancetype)init {
    [self doesNotRecognizeSelector:_cmd];
    return nil;
}

+ (NSArray<UDGame *> *)allGames {
    static NSArray<UDGame *> *games = nil;
    if (!games) {
        // the folders are each engine's BASEGAME (Doom 3, ioq3, iortcw
        // and OpenJK's q_shared.h / Licensee.h), the paks its file system's
        games = @[
            [[UDGame alloc] initWithType:UDGameTypeUnknown displayName:@"Auto Detect" identifier:@"unknown"
                    defaultGameDirectory:@"" pakFileExtension:@"pak"],
            [[UDGame alloc] initWithType:UDGameTypeQuake1 displayName:@"Quake 1" identifier:@"quake1"
                    defaultGameDirectory:@"id1" pakFileExtension:@"pak"],
            [[UDGame alloc] initWithType:UDGameTypeQuake2 displayName:@"Quake 2" identifier:@"quake2"
                    defaultGameDirectory:@"baseq2" pakFileExtension:@"pak"],
            [[UDGame alloc] initWithType:UDGameTypeDaikatana displayName:@"Daikatana" identifier:@"daikatana"
                    defaultGameDirectory:@"data" pakFileExtension:@"pak"],
            [[UDGame alloc] initWithType:UDGameTypeQuake3 displayName:@"Quake 3" identifier:@"quake3"
                    defaultGameDirectory:@"baseq3" pakFileExtension:@"pk3"],
            [[UDGame alloc] initWithType:UDGameTypeDoom3 displayName:@"Doom 3" identifier:@"doom3"
                    defaultGameDirectory:@"base" pakFileExtension:@"pk4"],
            [[UDGame alloc] initWithType:UDGameTypeRTCW displayName:@"Return to Castle Wolfenstein" identifier:@"rtcw"
                    defaultGameDirectory:@"main" pakFileExtension:@"pk3"],
            [[UDGame alloc] initWithType:UDGameTypeJediAcademy displayName:@"Jedi Academy" identifier:@"jka"
                    defaultGameDirectory:@"base" pakFileExtension:@"pk3"]
        ];
    }
    return games;
}

+ (UDGame *)gameWithType:(UDGameType)type {
    for (UDGame *g in [self allGames]) {
        if (g.type == type) {
            return g;
        }
    }
    return [[self allGames] objectAtIndex:0]; // default to Unknown/Auto Detect
}

+ (nullable UDGame *)gameWithDisplayName:(NSString *)displayName {
    for (UDGame *g in [self allGames]) {
        if ([g.displayName isEqualToString:displayName]) {
            return g;
        }
    }
    return nil;
}

+ (nullable UDGame *)gameWithIdentifier:(NSString *)identifier {
    for (UDGame *g in [self allGames]) {
        if ([g.identifier isEqualToString:identifier]) {
            return g;
        }
    }
    return nil;
}

@end
