#import <Foundation/Foundation.h>
#import "UDArchiveCodec.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDCodecRegistry : NSObject {
    NSMutableArray *_codecs;
}
/// The registry of the built-in formats: Quake's, Quake II's and
/// Daikatana's paks, Quake III's pk3s, Doom 3's pk4s, in that order.
+ (instancetype)sharedRegistry;
- (void)registerCodec:(id<UDArchiveCodec>)codec;
- (NSArray<id<UDArchiveCodec>> *)allCodecs;
- (NSArray<id<UDArchiveCodec>> *)codecCandidatesForURL:(NSURL *)url typeName:(nullable NSString *)typeName;
- (nullable id<UDArchiveCodec>)codecForURL:(NSURL *)url typeName:(nullable NSString *)typeName;
- (nullable id<UDArchiveCodec>)codecForFormatIdentifier:(NSString *)formatIdentifier;
/// The codec a document type named @a typeName is of: by its identifier,
/// its display name, or a name it had before; nil for none.
- (nullable id<UDArchiveCodec>)codecForTypeName:(NSString *)typeName;
/// Whether a codec's files have @a extension (any case): a pak's, by its name.
- (BOOL)hasCodecForFileExtension:(NSString *)extension;
@end

NS_ASSUME_NONNULL_END
