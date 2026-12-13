#import <Foundation/Foundation.h>
#import "UDWorkspaceProject.h"
#import "UDFileItem.h"
#import "UDDeclItem.h"

NS_ASSUME_NONNULL_BEGIN

@interface UDPathTree : NSObject

@property (strong) UDWorkspaceProject *root;

- (void)deleteAllItems;
- (void)addFileToTree:(NSString *)path;
- (void)addDeclToTree:(NSString *)path type:(declType_t)type declName:(NSString *)declName;
- (NSArray<UDWorkspaceItem *> *)topLevelNodes;   // the children of root

/// Its decls and files, depth-first.
- (NSArray<UDWorkspaceItem *> *)leaves;
/// Its decls and files whose text has @a query (any case): Quarry's Find.
- (NSArray<UDWorkspaceItem *> *)leavesContainingText:(NSString *)query inWorkspace:(UDGameWorkspace *)workspace;
/// A tree of its decls and files whose names match @a filter, Quarry's
/// (idStr_Filter's wildcards; without any, a name holding it); nil for an
/// empty filter: all of it.
- (nullable UDPathTree *)treeFilteredBy:(NSString *)filter;

@end

NS_ASSUME_NONNULL_END
