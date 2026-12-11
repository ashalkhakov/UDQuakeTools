LIBRARY_NAME = UDIcarus

OBJC_RUNTIME_LIB = ng
RUNTIME_VERSION = gnustep-2.0
GS_WITH_ARC = 1

include $(GNUSTEP_MAKEFILES)/common.make

UDLIBS_DIR = ..
include $(UDLIBS_DIR)/Libraries.make

UDIcarus_OBJC_FILES = \
    UDIcarusBlock.m \
    UDIcarusTokenizer.m \
    UDIcarusScript.m \
    UDIcarusSource.m \
    UDIcarusLanguage.m \
    UDIcarusText.m

UDIcarus_INCLUDE_DIRS = $(call ud_own_includes,UDIcarus)

UDIcarus_HEADER_FILES_DIR = .
UDIcarus_HEADER_FILES = \
    UDIcarusBlock.h \
    UDIcarusScript.h \
    UDIcarusLanguage.h \
    UDIcarusText.h

ADDITIONAL_LIB_DIRS += $(call ud_own_lib_dirs,UDIcarus)
UDIcarus_LIBRARIES_DEPEND_UPON += $(call ud_own_libs,UDIcarus)

$(LIBRARY_NAME)_LIBRARIES_DEPEND_UPON += $(UD_SYSTEM_LIBS)

include $(GNUSTEP_MAKEFILES)/library.make
