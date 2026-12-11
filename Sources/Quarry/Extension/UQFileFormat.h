/*---------------------------------------------------------------------------------------------
 *  UQFileFormat.h
 *
 *  A format a game profile's files may be in ("files": { "format": … }),
 *  by its name: the language mode UDCode edits its text in, the custom
 *  document Quarry opens it as (its editor), and the rule of the code that
 *  reads it for which paths are its (a .dat is ext_data only when it is
 *  weapons.dat or items.dat). The code is what supplies the formats; a
 *  profile only says which are where.
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>
#import "UQSourceDocument.h"

@class UDGameWorkspace;

NS_ASSUME_NONNULL_BEGIN

@interface UQFileFormat : NSObject

@property (nonatomic, readonly, copy) NSString *name;
/// Its text's language mode ("efx"), or nil for the one UDCode's registry
/// gives its extension.
@property (nonatomic, readonly, copy, nullable) NSString *languageMode;
/// The custom document it opens as, or none (a text document).
@property (nonatomic, readonly) UQSourceKind sourceKind;

/// Every format, by name.
+ (NSArray<UQFileFormat *> *)allFormats;
+ (nullable UQFileFormat *)formatNamed:(NSString *)name;
/// The format of the file at @a path in @a workspace: that of the first of
/// its profile's entries for the path whose format takes the path; nil for
/// a file it says nothing of.
+ (nullable UQFileFormat *)formatOfPath:(NSString *)path inWorkspace:(UDGameWorkspace *)workspace;
/// The formats @a workspace's profile names that none is called; nil when
/// it names none such.
+ (nullable NSError *)checkFormatsOfWorkspace:(UDGameWorkspace *)workspace;

/// Whether a file at @a path may be in it, by the rule of the code that
/// reads it.
- (BOOL)takesPath:(NSString *)path;

@end

NS_ASSUME_NONNULL_END
