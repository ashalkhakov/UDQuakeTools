# UDMenus' unit tests.
BUNDLE_NAME = UDMenusTests

OBJC_RUNTIME_LIB = ng
RUNTIME_VERSION = gnustep-2.0
GS_WITH_ARC = 1

include $(GNUSTEP_MAKEFILES)/common.make

UDLIBS_DIR = ../../Sources/Libraries
include $(UDLIBS_DIR)/Libraries.make

UDMenusTests_OBJC_FILES = \
    UDMenuTestFiles.m \
    UDMenuParserTests.m \
    UDMenuPaintingTests.m \
    UDMenuScriptingTests.m \
    UDMenuKeyHandlingTests.m \
    UDMenuEditingTests.m \
    UDMenuScriptCommandsTests.m \
    UDMenuConsoleTests.m \
    UDMenuDialectTests.m \
    UDMenuJATextTests.m \
    UDMenusRetailTests.m

UDMenusTests_INCLUDE_DIRS = \
    $(UDLIBS_INCLUDE_DIRS)

include ../UnitTests.make
