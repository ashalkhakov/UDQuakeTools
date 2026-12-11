/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDDeclFX.h — FX (idDeclFX).
 */

#import "UDDeclElement.h"

NS_ASSUME_NONNULL_BEGIN

/// One of an FX's actions, as idDeclFX::ParseSingleFXAction reads it: what
/// it does (its keyword: light, uselight, attachlight, model, usemodel,
/// particle, decal, sound, shake, attachentity, launch, shockwave) on what
/// (data), and the keywords it sets. A number it does not set is nil (0 to
/// the engine); vectors are their numbers, space-separated.
/// What an action's data names, by its kind (ParseSingleFXAction's).
typedef NS_ENUM(NSInteger, UDFXActionData) {
    UDFXActionDataNothing,
    UDFXActionDataMaterial,         ///< light, decal, attachlight
    UDFXActionDataModel,            ///< model
    UDFXActionDataEarlierAction,    ///< uselight, usemodel: an earlier light's or model's name
    UDFXActionDataDecl,             ///< particle, sound, attachentity, launch, shockwave
};

@interface UDFXAction : UDDeclPropertyElement
@property (nonatomic, copy, nullable) NSString *kind;
@property (nonatomic, copy, nullable) NSString *data;
@property (nonatomic, copy, nullable) NSString *name;
@property (nonatomic, copy, nullable) NSString *fire;
@property (nonatomic, copy, nullable) NSNumber *delay;
@property (nonatomic, copy, nullable) NSNumber *duration;
@property (nonatomic, copy, nullable) NSNumber *restart;
@property (nonatomic, copy, nullable) NSNumber *size;
@property (nonatomic, copy, nullable) NSNumber *fadeIn;
@property (nonatomic, copy, nullable) NSNumber *fadeOut;
@property (nonatomic, copy, nullable) NSNumber *rotate;
@property (nonatomic, copy, nullable) NSNumber *random1;
@property (nonatomic, copy, nullable) NSNumber *random2;
@property (nonatomic, copy, nullable) NSString *offset;
@property (nonatomic, copy, nullable) NSString *axis;
@property (nonatomic, copy, nullable) NSString *angle;
@property (nonatomic, copy, nullable) NSString *lightColor;
@property (nonatomic, copy, nullable) NSNumber *lightRadius;
@property (nonatomic, copy, nullable) NSNumber *shakeTime;
@property (nonatomic, copy, nullable) NSNumber *shakeAmplitude;
@property (nonatomic, copy, nullable) NSNumber *shakeDistance;
@property (nonatomic) BOOL shakeFalloff;
@property (nonatomic, copy, nullable) NSNumber *shakeImpulse;
@property (nonatomic) BOOL noshadows, particleTrackVelocity, trackOrigin, ignoreMaster;
/// What its data names: a decl's of @a declType (DECL_MAX_TYPES for none),
/// an earlier action's of the kind @a usedKind (light, model).
- (UDFXActionData)ud_dataNamesDeclType:(nullable declType_t *)declType usedKind:(NSString *_Nullable *_Nullable)usedKind;
@end

/// An FX: the joint it binds to, and its actions, TRANSIENT, as a table's
/// values are.
@interface UDDeclFX : UDDeclBase
@property (nonatomic, copy, nullable) NSString *bindTo;
@property (nonatomic, copy, nullable) NSArray<UDFXAction *> *actions;

/// A new action (idDeclFX::DefaultDefinition's) added at @a index (after
/// the last for the actions' count); where it went, NSNotFound for none.
- (NSUInteger)ud_addNewActionAtIndex:(NSUInteger)index;
/// The action at @a index taken out; NO for none.
- (BOOL)ud_removeActionAtIndex:(NSUInteger)index;
/// The action at @a index put before row @a row (as a drop above it puts
/// it); where it is then, NSNotFound where it does not move.
- (NSUInteger)ud_moveActionAtIndex:(NSUInteger)index toRow:(NSUInteger)row;
/// The named actions before @a action (all but it, where @a kinds is nil;
/// of @a kinds, those before it), and each one's kind in @a kindsOut.
- (NSArray<NSString *> *)ud_namesOfActionsBefore:(UDFXAction *)action kinds:(nullable NSArray<NSString *> *)kinds
                                        kindsOut:(nullable NSMutableArray<NSString *> *)kindsOut;
@end

NS_ASSUME_NONNULL_END
