# The extension's sources and resources, relative to Sources/Quarry: the
# bundle's (its GNUmakefile) and its tests' (Tests/Extension), which compile
# them in, each with its own prefix ($(QUARRY_DIR)/).
QUARRY_OBJC_FILES = \
    Compat/UniformTypeIdentifiersGNUstep/UniformTypeIdentifiers.m \
    Extension/UQExtension.m \
    Extension/UQProject.m \
    Extension/UQDeclDocument.m \
    Extension/UQEditorHost.m \
    Extension/UQSourceDocument.m \
    Extension/UQPakDocument.m \
    Extension/UQCommands.m \
    Extension/UQRunning.m \
    Extension/UQFindViewController.m \
    Window/UDNewDeclWindowController.m \
    Window/UDWorkspaceSettingsWindowController.m \
    ../PakManager/UDArchiveDocument.m \
    ../PakManager/UDArchiveBrowserController.m \
    ../PakManager/UDFileActionService.m \
    ../PakManager/UDTextPreviewController.m \
    Model/UDDeclItem.m \
    Model/UDFileItem.m \
    Model/UDFolder.m \
    Model/UDPathTree.m \
    Model/UDWorkspaceItem.m \
    Model/UDWorkspaceProject.m \
    Documents/UDBaseDocument.m \
    Documents/UDDeclDocument.m \
    Documents/UDImageFileDocument.m \
    Documents/UDTextFileDocument.m \
    Editors/UDBaseEditorViewController.m \
    Editors/UDTextEditorViewController.m \
    Editors/UDStructuredTextEditorViewController.m \
    Editors/UDImageViewerViewController.m \
    Editors/UDTopClipView.m \
    Editors/UDReferencePicker.m \
    Editors/UDExpressionTextStorage.m \
    Editors/UDExpressionEditor.m \
    Editors/UDDeclEditorViewController.m \
    Editors/Decls/UDPDAEditorViewController.m \
    Editors/Decls/UDTableEditorViewController.m \
    Editors/Decls/UDSkinEditorViewController.m \
    Editors/Decls/UDEntityDefEditorViewController.m \
    Editors/Decls/UDSoundEditorViewController.m \
    Editors/Decls/UDParticleEditorViewController.m \
    Editors/Decls/UDFXEditorViewController.m \
    Editors/Decls/UDAFEditorViewController.m \
    Editors/Decls/UDMaterialEditorViewController.m \
    Editors/Decls/UDShaderEditorViewController.m \
    Preview/UDParticlePreview.m \
    Preview/UDShaderPreview.m \
    Preview/UDTransportController.m \
    Preview/UDFXTimelineView.m \
    Preview/UDEffectPreview.m \
    GUIEditor/UDGuiPlayer.m \
    GUIEditor/UDGuiEditorOptionsController.m \
    GUIEditor/UDGuiItemPropertiesController.m \
    GUIEditor/UDGuiScriptsController.m \
    GUIEditor/UDGuiView.m \
    GUIEditor/UDGuiGLView.m \
    GUIEditor/UDGuiEditorViewController.m \
    MenuEditor/UDMenuPlayer.m \
    MenuEditor/UDMenuView.m \
    MenuEditor/UDMenuCanvas.m \
    MenuEditor/UDMenuEditorViewController.m \
    EffectEditor/UDEffectTimelineView.m \
    EffectEditor/UDEffectStageView.m \
    EffectEditor/UDEffectEditorViewController.m \
    Configs/UDConfigEditing.m \
    Configs/UDAnimationConfigEditorViewController.m \
    Configs/UDModelSkinEditorViewController.m \
    Configs/UDArenaEditorViewController.m \
    Scripts/UDScriptServer.m \
    Window/UDTabBadge.m \
    Window/UDTextPromptPanel.m \
    ThirdParty/DMTabBar/DMTabBar.m \
    ThirdParty/DMTabBar/DMTabBarItem.m

# The grammars, the extension's own modes (UDCodeExtension/Resources/LanguageInfo.plist).
QUARRY_C_FILES = \
    ../../tree-sitter-idscript/src/parser.c \
    ../../tree-sitter-iddecl/src/parser.c \
    ../../tree-sitter-idshader/src/parser.c \
    ../../tree-sitter-wolfscript/src/parser.c \
    ../../tree-sitter-efx/src/parser.c

QUARRY_RESOURCE_FILES = \
    Quarry.png \
    Resources/UQEditorHost.xib \
    Resources/UQEditorMenus.xib \
    Resources/UQFind.xib \
    Resources/UDNewDecl.xib \
    Resources/UDWorkspaceSettings.xib \
    ../PakManager/UDArchiveBrowser.xib \
    Resources/UDPDAEditorView.xib \
    Resources/UDTableEditorView.xib \
    Resources/UDSkinEditorView.xib \
    Resources/UDEntityDefEditorView.xib \
    Resources/UDSoundEditorView.xib \
    Resources/UDParticleEditorView.xib \
    Resources/UDGuiViewerView.xib \
    Resources/UDMenuViewerView.xib \
    Resources/UDEffectView.xib \
    Resources/UDAnimationConfigView.xib \
    Resources/UDModelSkinView.xib \
    Resources/UDArenaView.xib \
    Resources/UDTransportBar.xib \
    Resources/UDGuiEditorOptions.xib \
    Resources/UDReferencePicker.xib \
    Resources/UDExpressionEditor.xib \
    Resources/UDFXEditorView.xib \
    Resources/UDAFEditorView.xib \
    Resources/UDMaterialEditorView.xib \
    Resources/UDShaderEditorView.xib \
    Resources/UDPDAAudioEditorView.xib \
    Resources/UDPDAEmailEditorView.xib \
    Resources/UDPDAVideoEditorView.xib \
    Resources/en.lproj/UDImageViewerView.xib \
    en.lproj/UDTextEditorView.xib \
    ../../UDCodeExtension/Resources/LanguageInfo.plist \
    ../../UDCodeExtension/Resources/highlights-idscript.scm \
    ../../UDCodeExtension/Resources/highlights-iddecl.scm \
    ../../UDCodeExtension/Resources/highlights-idshader.scm \
    ../../UDCodeExtension/Resources/highlights-wolfscript.scm \
    ../../UDCodeExtension/Resources/outline-wolfscript.scm \
    ../../UDCodeExtension/Resources/highlights-efx.scm \
    ../../UDCodeExtension/Resources/outline-efx.scm
