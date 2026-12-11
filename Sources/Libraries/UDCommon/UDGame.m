/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDGame.m — an engine; what its game is made of is its built-in profile's.
 */

#import "UDGame.h"
#import "UDGameProfile.h"

@implementation UDGame

@synthesize type = _type;
@synthesize identifier = _identifier;

- (instancetype)initWithType:(UDGameType)type identifier:(NSString *)identifier {
    self = [super init];
    if (self) {
        _type = type;
        _identifier = [identifier copy];
    }
    return self;
}

- (instancetype)init {
    [self doesNotRecognizeSelector:_cmd];
    return nil;
}

- (NSString *)displayName {
    if (_type == UDGameTypeUnknown) return @"Auto Detect";
    return [UDGameProfile builtInProfileWithIdentifier:_identifier].displayName ?: _identifier;
}

+ (NSArray<UDGame *> *)allGames {
    static NSArray<UDGame *> *games = nil;
    if (!games) {
        games = @[
            [[UDGame alloc] initWithType:UDGameTypeUnknown identifier:@"unknown"],
            [[UDGame alloc] initWithType:UDGameTypeQuake1 identifier:@"quake1"],
            [[UDGame alloc] initWithType:UDGameTypeQuake2 identifier:@"quake2"],
            [[UDGame alloc] initWithType:UDGameTypeDaikatana identifier:@"daikatana"],
            [[UDGame alloc] initWithType:UDGameTypeQuake3 identifier:@"quake3"],
            [[UDGame alloc] initWithType:UDGameTypeDoom3 identifier:@"doom3"],
            [[UDGame alloc] initWithType:UDGameTypeRTCW identifier:@"rtcw"],
            [[UDGame alloc] initWithType:UDGameTypeJediAcademy identifier:@"jka"]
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
