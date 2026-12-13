/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDDeclPDA.h — PDAs, emails, audio logs and videos (idDeclPDA and its kin).
 */

#import "UDDeclBase.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDDeclPDA : UDDeclBase

@property (nonatomic, copy, nullable) NSString *pdaName;
@property (nonatomic, copy, nullable) NSString *fullName;
@property (nonatomic, copy, nullable) NSString *icon;
@property (nonatomic, copy, nullable) NSString *ident;
@property (nonatomic, copy, nullable) NSString *post;
@property (nonatomic, copy, nullable) NSString *title;
@property (nonatomic, copy, nullable) NSString *security;

@property (nonatomic, strong, nullable) NSSet<__kindof UDDeclBase *> *audios;
@property (nonatomic, strong, nullable) NSSet<__kindof UDDeclBase *> *emails;
@property (nonatomic, strong, nullable) NSSet<__kindof UDDeclBase *> *videos;

/// A new id, as the editor makes one ("<1000-9998>-<00-FE>").
+ (NSString *)ud_newIdent;
/// A new child decl of @a typeName (email, audio, video) for it, in
/// @a context (the PDA's or a child context of it): named for it with the
/// first name the decl manager has not (<pda>_<type>_N), in its source
/// file. The incremental store creates the decl when it is saved down to
/// it. Nil where the model has no such entity.
- (nullable __kindof UDDeclBase *)ud_newChildOfTypeName:(NSString *)typeName inContext:(NSManagedObjectContext *)context
                                            declManager:(nullable idDeclManager *)declManager;
/// @a children taken out of its relationship @a key (emails, audios,
/// videos); each decl stays in its file.
- (void)ud_removeChildren:(NSArray<UDDeclBase *> *)children fromRelationship:(NSString *)key;

@end

@interface UDDeclEmail : UDDeclBase

@property (nonatomic, copy, nullable) NSString *from;
@property (nonatomic, copy, nullable) NSString *to;
@property (nonatomic, copy, nullable) NSString *subject;
@property (nonatomic, copy, nullable) NSString *date;
@property (nonatomic, copy, nullable) NSString *body;
@property (nonatomic, copy, nullable) NSString *image;

@property (nonatomic, strong, nullable) UDDeclPDA *pda;

@end

@interface UDDeclAudio : UDDeclBase

@property (nonatomic, copy, nullable) NSString *audioName;
@property (nonatomic, copy, nullable) NSString *audio;
@property (nonatomic, copy, nullable) NSString *info;
@property (nonatomic, copy, nullable) NSString *preview;

@property (nonatomic, strong, nullable) UDDeclPDA *pda;

@end

@interface UDDeclVideo : UDDeclBase

@property (nonatomic, copy, nullable) NSString *videoName;
@property (nonatomic, copy, nullable) NSString *video;
@property (nonatomic, copy, nullable) NSString *audio;
@property (nonatomic, copy, nullable) NSString *info;
@property (nonatomic, copy, nullable) NSString *preview;

@property (nonatomic, strong, nullable) UDDeclPDA *pda;

@end

NS_ASSUME_NONNULL_END
