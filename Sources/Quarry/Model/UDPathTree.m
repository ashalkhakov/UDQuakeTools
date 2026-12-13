#import "UDPathTree.h"
#import "UDFolder.h"
#import "idStr.h"

@implementation UDPathTree

- (instancetype)init {
    self = [super init];
    if (self) {
        _root = [[UDWorkspaceProject alloc] initWithName:@"" path:nil];
    }
    return self;
}

- (void)deleteAllItems {
    [self.root removeAllChildren];
}

- (void)addFileToTree:(NSString *)path {
    NSArray *components = [path componentsSeparatedByString:@"/"];
    UDWorkspaceItem *current;
    NSInteger i, n;

    current = self.root;
    n = components.count;
    for (i = 0; i < n-1; i++) {
        NSString *comp = [components objectAtIndex:i];
        if (comp.length == 0) {
            continue;
        }

        UDWorkspaceItem *child = nil;
        for (UDWorkspaceItem *c in current.children) {
            if ([c.name isEqualToString:comp]) {
                child = c;
                break;
            }
        }
        if (!child) {
            child = [[UDFolder alloc] initWithName:comp path:path];
            [current addChild:child];
        }
        current = child;
    }
    
    // Leaf gets the resource
    UDFileItem *fileItem = [[UDFileItem alloc] initWithPath:path];
    [current addChild:fileItem];
}

- (void)addDeclToTree:(NSString *)path type:(declType_t)type declName:(NSString *)declName {
    NSArray *components = [path componentsSeparatedByString:@"/"];
    UDWorkspaceItem *current;
    NSInteger i, n;

    current = self.root;
    n = components.count;
    for (i = 0; i < n-1; i++) {
        NSString *comp = [components objectAtIndex:i];
        if (comp.length == 0) {
            continue;
        }

        UDWorkspaceItem *child = nil;
        for (UDWorkspaceItem *c in current.children) {
            if ([c.name isEqualToString:comp]) {
                child = c;
                break;
            }
        }
        if (!child) {
            child = [[UDFolder alloc] initWithName:comp path:path];
            [current addChild:child];
        }
        current = child;
    }
    
    // Leaf gets the resource
    UDDeclItem *declItem = [[UDDeclItem alloc] initWithType:type declName:declName path:path];
    [current addChild:declItem];
}

- (NSArray<UDWorkspaceItem *> *)topLevelNodes {
    return self.root.children;
}

- (NSArray<UDWorkspaceItem *> *)leaves {
    NSMutableArray *leaves = [NSMutableArray array];
    for (UDWorkspaceItem *top in self.topLevelNodes) [self _addLeavesOf:top to:leaves];
    return leaves;
}

- (void)_addLeavesOf:(UDWorkspaceItem *)node to:(NSMutableArray *)leaves {
    if (node.kind == UDWorkspaceItemKindDecl || node.kind == UDWorkspaceItemKindFile) [leaves addObject:node];
    for (UDWorkspaceItem *child in node.children) [self _addLeavesOf:child to:leaves];
}

- (NSArray<UDWorkspaceItem *> *)leavesContainingText:(NSString *)query inWorkspace:(UDGameWorkspace *)workspace {
    NSMutableArray *found = [NSMutableArray array];
    for (UDWorkspaceItem *node in self.leaves) {
        if ([node matchesTextSearch:query inWorkspace:workspace]) [found addObject:node];
    }
    return found;
}

- (UDPathTree *)treeFilteredBy:(NSString *)filter {
    if (!filter.length) return nil;
    NSString *pattern = [filter containsString:@"*"] || [filter containsString:@"?"] ? filter
                                                                                       : [NSString stringWithFormat:@"*%@*", filter];
    UDPathTree *shown = [[UDPathTree alloc] init];
    for (UDWorkspaceItem *node in self.leaves) {
        if (!idStr_Filter(pattern.UTF8String, node.name.UTF8String, NO)) continue;
        if (node.kind == UDWorkspaceItemKindDecl) {
            UDDeclItem *decl = (UDDeclItem *)node;
            [shown addDeclToTree:decl.path type:decl.type declName:decl.declName];
        } else {
            [shown addFileToTree:node.path];
        }
    }
    return shown;
}

@end
