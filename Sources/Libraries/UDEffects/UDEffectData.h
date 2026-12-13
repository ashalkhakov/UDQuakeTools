/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDEffectData.h — not public: what the library compiles in of
 * Data/effects.json (UDEffectConstants.inc, UDEffectWords.inc; rerun
 * Scripts/gen-effects-tables.py after editing the data), and what the
 * reading needs of a word beyond its public face.
 */

#import <Foundation/Foundation.h>
#import "UDEffectDialect.h"

#include "UDEffectConstants.inc"

NS_ASSUME_NONNULL_BEGIN

/// The games a word is known in.
enum { UDEffectGameSP = 1, UDEffectGameMP = 2 };

/// A word of the data: its name, the word it stands for (or NULL), its
/// syntax, our summary, its value (a type's, a flag's bits, a value group's
/// shift, a material impact's number), its games, how a key's value is
/// read and into what.
typedef struct {
    const char *name;
    const char *_Nullable alias;
    const char *syntax;
    const char *summary;
    uint32_t value;
    uint8_t games;
    UDEffectRead read;
    UDEffectField field;
} UDEffectRow;

@interface UDEffectWord ()
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *canonicalName;
@property (nonatomic, copy) NSString *summary;
@property (nonatomic, copy) NSString *syntax;
@property (nonatomic) uint32_t value;
/// How a key's value is read, and into what (a primitive's keys).
@property (nonatomic) UDEffectRead read;
@property (nonatomic) UDEffectField field;
@end

@interface UDEffectDialect (UDEffectData)
/// The other game's dialect.
@property (nonatomic, readonly) UDEffectDialect *otherDialect;
@end

NS_ASSUME_NONNULL_END
