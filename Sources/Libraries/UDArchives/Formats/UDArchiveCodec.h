#import <Foundation/Foundation.h>

@class UDArchive;
@class UDArchiveEditor;

NS_ASSUME_NONNULL_BEGIN

@protocol UDArchiveCodec <NSObject>
@property (nonatomic, readonly, copy) NSString *formatIdentifier;
/// Its name as a person knows it, a document type's ("Quake PAK Archive").
@property (nonatomic, readonly, copy) NSString *displayName;
/// The extension its files have ("pak").
@property (nonatomic, readonly, copy) NSString *fileExtension;
/// The names a document type of it goes by: its identifier, its display
/// name, and any it had before.
@property (nonatomic, readonly, copy) NSArray<NSString *> *typeNames;

- (BOOL)canReadURL:(NSURL *)url;
- (nullable UDArchive *)readArchiveFromURL:(NSURL *)url error:(NSError **)error;
- (BOOL)writeArchive:(UDArchive *)archive toURL:(NSURL *)url error:(NSError **)error;
- (BOOL)writeEditedArchive:(UDArchiveEditor *)editor toURL:(NSURL *)url error:(NSError **)error;
@end

NS_ASSUME_NONNULL_END
