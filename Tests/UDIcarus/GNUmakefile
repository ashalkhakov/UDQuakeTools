# UDIcarus' unit tests.
BUNDLE_NAME = UDIcarusTests

OBJC_RUNTIME_LIB = ng
RUNTIME_VERSION = gnustep-2.0
GS_WITH_ARC = 1

include $(GNUSTEP_MAKEFILES)/common.make

UDLIBS_DIR = ../../Sources/Libraries
include $(UDLIBS_DIR)/Libraries.make

UDIcarusTests_OBJC_FILES = \
    UDIcarusScriptTests.m \
    UDIcarusTextTests.m \
    UDIcarusRetailTests.m

UDIcarusTests_INCLUDE_DIRS = \
    $(UDLIBS_INCLUDE_DIRS)

include ../UnitTests.make
