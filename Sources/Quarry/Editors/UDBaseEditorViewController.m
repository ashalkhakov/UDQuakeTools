#import "UDBaseEditorViewController.h"
#import "UDTabBadge.h"
#import "UDBaseDocument.h"
#import "UDFileItem.h"
#import "UDDeclItem.h"
#import "UDTextEditorViewController.h"
#import "UDGuiEditorViewController.h"
#import "UDImageViewerViewController.h"
#import "UDPDAEditorViewController.h"
#import "UDTableEditorViewController.h"
#import "UDSkinEditorViewController.h"
#import "UDEntityDefEditorViewController.h"
#import "UDSoundEditorViewController.h"
#import "UDParticleEditorViewController.h"
#import "UDFXEditorViewController.h"
#import "UDAFEditorViewController.h"
#import "UDMaterialEditorViewController.h"
#import "UDShaderEditorViewController.h"
#ifdef GNUSTEP
#import "UniformTypeIdentifiersGNUstep/UniformTypeIdentifiers.h"
#else
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#endif

@implementation UDBaseEditorViewController

+ (Class)editorClassForDeclType:(int)type {
    switch ((declType_t)type) {
    case DECL_PDA: return [UDPDAEditorViewController class];
    case DECL_TABLE: return [UDTableEditorViewController class];
    case DECL_SKIN: return [UDSkinEditorViewController class];
    case DECL_ENTITYDEF: case DECL_MAPDEF: return [UDEntityDefEditorViewController class];
    case DECL_SOUND: return [UDSoundEditorViewController class];
    case DECL_PARTICLE: return [UDParticleEditorViewController class];
    case DECL_FX: return [UDFXEditorViewController class];
    case DECL_AF: return [UDAFEditorViewController class];
    case DECL_MATERIAL: return [UDMaterialEditorViewController class];
    case DECL_SHADER: return [UDShaderEditorViewController class];
    default: return Nil;
    }
}

+ (NSString *)languageForDeclType:(int)type {
    return (declType_t)type == DECL_SHADER ? @"idshader" : @"iddecl";
}

- (void)showInspectorPaneTitled:(NSString *)title {
    id<UDEditorHosting> controller = self.host ?: (id<UDEditorHosting>)self.view.window.windowController;
    if ([controller respondsToSelector:@selector(showInspectorPaneTitled:)]) [controller showInspectorPaneTitled:title];
}

- (UDBaseDocument *)editorDocument {
    // Subclasses each declare their own typed `document` property; pick it
    // up generically via KVC so the base class needs no storage of its own.
    if ([self respondsToSelector:NSSelectorFromString(@"document")]) {
        id document = [self valueForKey:@"document"];
        if ([document isKindOfClass:[UDBaseDocument class]]) {
            return document;
        }
    }
    return nil;
}

+ (instancetype)editorViewControllerForWorkspaceItem:(UDWorkspaceItem *)item inWorkspace:(UDGameWorkspace *)workspace {
    
    if (item.kind == UDWorkspaceItemKindGroup) {
        return nil;
    }

    if (item.kind == UDWorkspaceItemKindFile) {
        UDFileItem *fileItem = (UDFileItem *)item;
        NSString *uti = fileItem.fileUTI ?: @"";
        
        // Image types
        if (@available(macOS 11.0, *)) {
            UTType *fileType = [UTType typeWithIdentifier:uti];
            if ([fileType conformsToType:UTTypeImage]) {
                UDImageViewerViewController *vc = [[UDImageViewerViewController alloc] init];
                vc.item = item;
                vc.workspace = workspace;
                return vc;
            }
        } else {
            if (UTTypeConformsTo((__bridge CFStringRef)uti, kUTTypeImage)) {
                UDImageViewerViewController *vc = [[UDImageViewerViewController alloc] init];
                vc.item = item;
                vc.workspace = workspace;
                return vc;
            }
        }
        
        // A GUI, running
        if ([fileItem.path.pathExtension caseInsensitiveCompare:@"gui"] == NSOrderedSame) {
            UDGuiEditorViewController *vc = [[UDGuiEditorViewController alloc] init];
            vc.item = item;
            vc.workspace = workspace;
            return vc;
        }

        // Default: text editor
        UDTextEditorViewController *vc = [[UDTextEditorViewController alloc] init];
        vc.item = item;
        vc.workspace = workspace;
        return vc;
    }
    
    if (item.kind == UDWorkspaceItemKindDecl) {
        UDDeclItem *declItem = (UDDeclItem *)item;
        
        // The structured editors; the rest, as text.
        Class editorClass = [self editorClassForDeclType:declItem.type];
        if (editorClass != Nil) {
            UDBaseEditorViewController *vc = [[editorClass alloc] init];
            vc.item = item;
            vc.workspace = workspace;
            return vc;
        } else {
            // Default: text editor
            UDTextEditorViewController *vc = [[UDTextEditorViewController alloc] init];
            vc.item = item;
            vc.workspace = workspace;
            return vc;
        }
    }
    
    return nil;
}

@end

@implementation NSView (UDGNUstepLayoutFixes)

- (void)ud_disableScrollerAutohideRecursively {
#if !defined(__APPLE__)
    if ([self isKindOfClass:[NSScrollView class]]) {
        [(NSScrollView *)self setAutohidesScrollers:NO];
    }
    for (NSView *subview in self.subviews) {
        [subview ud_disableScrollerAutohideRecursively];
    }
#endif
}

@end

@implementation UDEditorPane

+ (instancetype)paneWithTitle:(NSString *)title letters:(NSString *)letters
                          red:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue view:(NSView *)view {
    UDEditorPane *pane = [[self alloc] init];
    pane->_title = [title copy];
    pane->_letters = [letters copy];
    pane->_red = red;
    pane->_green = green;
    pane->_blue = blue;
    pane->_view = view;
    return pane;
}

- (NSImage *)badge {
    return [NSImage ud_badgeWithLetters:_letters red:_red green:_green blue:_blue];
}

@end
