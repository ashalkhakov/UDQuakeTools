/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDGame.h — Domain model representing a game profile.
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
    UDGameTypeJediAcademy       // Jedi Knight: Jedi Academy (OpenJK)
};

@interface UDGame : NSObject {
    UDGameType _type;
    NSString *_displayName;
    NSString *_identifier;
    NSString *_defaultGameDirectory;
    NSString *_pakFileExtension;
}

@property (nonatomic, readonly) UDGameType type;
@property (nonatomic, readonly, copy) NSString *displayName;
@property (nonatomic, readonly, copy) NSString *identifier;
/// The folder the game's own files are in under its base path, as its
/// engine names it (BASEGAME: "baseq3", "main", "base"); empty when unknown.
@property (nonatomic, readonly, copy) NSString *defaultGameDirectory;
/// The extension of the game's paks, without its dot ("pk3", "pk4").
@property (nonatomic, readonly, copy) NSString *pakFileExtension;

- (instancetype)initWithType:(UDGameType)type
                 displayName:(NSString *)displayName
                  identifier:(NSString *)identifier
        defaultGameDirectory:(NSString *)defaultGameDirectory
            pakFileExtension:(NSString *)pakFileExtension NS_DESIGNATED_INITIALIZER;

// Spelled out: GNUstep's NS_UNAVAILABLE is empty.
- (instancetype)init __attribute__((unavailable));
+ (instancetype)new __attribute__((unavailable));

+ (NSArray<UDGame *> *)allGames;
+ (UDGame *)gameWithType:(UDGameType)type;
+ (nullable UDGame *)gameWithDisplayName:(NSString *)displayName;
+ (nullable UDGame *)gameWithIdentifier:(NSString *)identifier;

@end

NS_ASSUME_NONNULL_END
