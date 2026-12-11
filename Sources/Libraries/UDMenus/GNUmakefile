LIBRARY_NAME = UDMenus

OBJC_RUNTIME_LIB = ng
RUNTIME_VERSION = gnustep-2.0
GS_WITH_ARC = 1

include $(GNUSTEP_MAKEFILES)/common.make

UDLIBS_DIR = ..
include $(UDLIBS_DIR)/Libraries.make

UDMenus_OBJC_FILES = \
    UDMenuDialect.m \
    UDMenuSource.m \
    UDMenuWindow.m \
    UDMenuItem.m \
    UDMenu.m \
    UDMenuDisplay.m \
    UDMenuFontInfo.m \
    UDMenuJAFont.m \
    UDStringEdPackage.m \
    UDMenuRenderer.m \
    UDMenuPainting.m \
    UDMenuScripting.m \
    UDMenuCapture.m \
    UDMenuKeyHandling.m \
    UDMenuEditing.m \
    UDMenuScriptCommands.m \
    UDMenuKeyBindings.m \
    UDMenuConsole.m

UDMenus_INCLUDE_DIRS = $(call ud_own_includes,UDMenus)

UDMenus_HEADER_FILES_DIR = .
UDMenus_HEADER_FILES = \
    UDMenuDefs.h \
    UDMenuDialect.h \
    UDMenuSource.h \
    UDMenuWindow.h \
    UDMenuItem.h \
    UDMenu.h \
    UDMenuDisplay.h \
    UDMenuFontInfo.h \
    UDMenuJAFont.h \
    UDStringEdPackage.h \
    UDMenuRendering.h \
    UDMenuRenderer.h \
    UDMenuPainting.h \
    UDMenuScripting.h \
    UDMenuKeyCodes.h \
    UDMenuCapture.h \
    UDMenuKeyHandling.h \
    UDMenuEditing.h \
    UDMenuScriptCommands.h \
    UDMenuKeyBindings.h \
    UDMenuConsole.h

ADDITIONAL_LIB_DIRS += $(call ud_own_lib_dirs,UDMenus)
UDMenus_LIBRARIES_DEPEND_UPON += $(call ud_own_libs,UDMenus)

# Core Data on GNUstep is FreeCoreData.
ADDITIONAL_NATIVE_LIBS += CoreData

# idFileSystem and idLexer call CFString's functions (gnustep-corebase);
# the archives read zip (minizip) and write it (UDZipWriter) with zlib.
$(LIBRARY_NAME)_LIBRARIES_DEPEND_UPON += $(UD_SYSTEM_LIBS)

include $(GNUSTEP_MAKEFILES)/library.make
