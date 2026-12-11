LIBRARY_NAME = UDExtData

OBJC_RUNTIME_LIB = ng
RUNTIME_VERSION = gnustep-2.0
GS_WITH_ARC = 1

include $(GNUSTEP_MAKEFILES)/common.make

UDLIBS_DIR = ..
include $(UDLIBS_DIR)/Libraries.make

UDExtData_OBJC_FILES = \
    UDExtTokenizer.m \
    UDExtFile.m \
    UDExtBlockReader.m \
    UDExtTables.m \
    UDExtVehicles.m \
    UDExtSabers.m \
    UDExtNPCs.m \
    UDExtDat.m \
    UDSiegeFile.m \
    UDExtSource.m \
    UDExtFileEditing.m \
    UDExtBlockIndex.m

UDExtData_INCLUDE_DIRS = $(call ud_own_includes,UDExtData)

UDExtData_HEADER_FILES_DIR = .
UDExtData_HEADER_FILES = \
    UDExtFile.h \
    UDSiegeFile.h \
    UDExtSource.h \
    UDExtBlockIndex.h

ADDITIONAL_LIB_DIRS += $(call ud_own_lib_dirs,UDExtData)
UDExtData_LIBRARIES_DEPEND_UPON += $(call ud_own_libs,UDExtData)

$(LIBRARY_NAME)_LIBRARIES_DEPEND_UPON += $(UD_SYSTEM_LIBS)

include $(GNUSTEP_MAKEFILES)/library.make
