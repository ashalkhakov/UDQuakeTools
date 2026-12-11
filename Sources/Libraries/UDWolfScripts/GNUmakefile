LIBRARY_NAME = UDWolfScripts

OBJC_RUNTIME_LIB = ng
RUNTIME_VERSION = gnustep-2.0
GS_WITH_ARC = 1

include $(GNUSTEP_MAKEFILES)/common.make

UDLIBS_DIR = ..
include $(UDLIBS_DIR)/Libraries.make

UDWolfScripts_OBJC_FILES = \
    UDWolfScriptLanguage.m \
    UDWolfScript.m \
    UDWolfMap.m \
    UDWolfSoundScripts.m \
    UDWolfScriptWorld.m

UDWolfScripts_INCLUDE_DIRS = $(call ud_own_includes,UDWolfScripts)

UDWolfScripts_HEADER_FILES_DIR = .
UDWolfScripts_HEADER_FILES = \
    UDWolfScriptLanguage.h \
    UDWolfScript.h \
    UDWolfMap.h \
    UDWolfSoundScripts.h \
    UDWolfScriptWorld.h

ADDITIONAL_LIB_DIRS += $(call ud_own_lib_dirs,UDWolfScripts)
UDWolfScripts_LIBRARIES_DEPEND_UPON += $(call ud_own_libs,UDWolfScripts)

$(LIBRARY_NAME)_LIBRARIES_DEPEND_UPON += $(UD_SYSTEM_LIBS)

include $(GNUSTEP_MAKEFILES)/library.make
