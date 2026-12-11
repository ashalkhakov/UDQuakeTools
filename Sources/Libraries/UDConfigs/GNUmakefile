LIBRARY_NAME = UDConfigs

OBJC_RUNTIME_LIB = ng
RUNTIME_VERSION = gnustep-2.0
GS_WITH_ARC = 1

include $(GNUSTEP_MAKEFILES)/common.make

UDLIBS_DIR = ..
include $(UDLIBS_DIR)/Libraries.make

UDConfigs_OBJC_FILES = \
    UDConfigText.m \
    UDAnimationConfig.m \
    UDSkin.m \
    UDInfoFile.m

UDConfigs_INCLUDE_DIRS = $(call ud_own_includes,UDConfigs)

UDConfigs_HEADER_FILES_DIR = .
UDConfigs_HEADER_FILES = \
    UDConfigText.h \
    UDAnimationConfig.h \
    UDSkin.h \
    UDInfoFile.h

ADDITIONAL_LIB_DIRS += $(call ud_own_lib_dirs,UDConfigs)
UDConfigs_LIBRARIES_DEPEND_UPON += $(call ud_own_libs,UDConfigs)

$(LIBRARY_NAME)_LIBRARIES_DEPEND_UPON += $(UD_SYSTEM_LIBS)

include $(GNUSTEP_MAKEFILES)/library.make
