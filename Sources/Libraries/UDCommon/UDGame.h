/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDGame.h — an engine: whose file system, renderer and images a game
 * profile (UDGameProfile) has. What a game is made of, its folders and
 * paks included, is its built-in profile's (Games/<identifier>.json).
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, UDGameType) {
    UDGameTypeUnknown = 0,
    UDGameTypeQuake1,
    UDGameTypeQuake2,
    UDGameTypeDaikatana,
    UDGameTypeQuake3,
    UDGameTypeDoom3,
    UDGameTypeRTCW,             // Return to Castle Wolfenstein (iortcw)
    UDGameTypeJediAcademy       // Jedi Knight: Jedi Academy
};

@interface UDGame : NSObject {
    UDGameType _type;
    NSString *_identifier;
}

@property (nonatomic, readonly) UDGameType type;
/// The engine's name ("quake3"): a profile's "engine", and its built-in
/// profile's identifier.
@property (nonatomic, readonly, copy) NSString *identifier;
/// Its built-in profile's name ("Quake 3"); "Auto Detect" for the unknown one.
@property (nonatomic, readonly, copy) NSString *displayName;

- (instancetype)initWithType:(UDGameType)type identifier:(NSString *)identifier NS_DESIGNATED_INITIALIZER;

// Spelled out: GNUstep's NS_UNAVAILABLE is empty.
- (instancetype)init __attribute__((unavailable));
+ (instancetype)new __attribute__((unavailable));

+ (NSArray<UDGame *> *)allGames;
+ (UDGame *)gameWithType:(UDGameType)type;
+ (nullable UDGame *)gameWithDisplayName:(NSString *)displayName;
+ (nullable UDGame *)gameWithIdentifier:(NSString *)identifier;

@end

NS_ASSUME_NONNULL_END
