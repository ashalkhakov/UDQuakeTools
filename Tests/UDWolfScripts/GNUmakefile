# UDWolfScripts' unit tests.
BUNDLE_NAME = UDWolfScriptsTests

OBJC_RUNTIME_LIB = ng
RUNTIME_VERSION = gnustep-2.0
GS_WITH_ARC = 1

include $(GNUSTEP_MAKEFILES)/common.make

UDLIBS_DIR = ../../Sources/Libraries
include $(UDLIBS_DIR)/Libraries.make

UDWolfScriptsTests_OBJC_FILES = \
    UDWolfScriptTests.m \
    UDWolfScriptsRetailTests.m \
    UDWolfScriptWorldTests.m

UDWolfScriptsTests_INCLUDE_DIRS = \
    $(UDLIBS_INCLUDE_DIRS)

include ../UnitTests.make
