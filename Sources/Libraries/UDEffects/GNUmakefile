LIBRARY_NAME = UDEffects

OBJC_RUNTIME_LIB = ng
RUNTIME_VERSION = gnustep-2.0
GS_WITH_ARC = 1

include $(GNUSTEP_MAKEFILES)/common.make

UDLIBS_DIR = ..
include $(UDLIBS_DIR)/Libraries.make

UDEffects_OBJC_FILES = \
    UDGenericParser2.m \
    UDEffectDialect.m \
    UDEffectTemplate.m \
    UDEffectFile.m \
    UDEffectPieces.m \
    UDEffectSystem.m \
    UDEffectFloor.m

# The data is compiled in: UDEffectWords.inc and UDEffectConstants.inc are
# made from Data/effects.json by Scripts/gen-effects-tables.py (rerun it
# after editing the data).

UDEffects_INCLUDE_DIRS = $(call ud_own_includes,UDEffects)

UDEffects_HEADER_FILES_DIR = .
UDEffects_HEADER_FILES = \
    UDGenericParser2.h \
    UDEffectDialect.h \
    UDEffectTemplate.h \
    UDEffectFile.h \
    UDEffectSystem.h \
    UDEffectFloor.h

ADDITIONAL_LIB_DIRS += $(call ud_own_lib_dirs,UDEffects)
UDEffects_LIBRARIES_DEPEND_UPON += $(call ud_own_libs,UDEffects)

# Core Data on GNUstep is FreeCoreData (UDDecls).
ADDITIONAL_NATIVE_LIBS += CoreData

$(LIBRARY_NAME)_LIBRARIES_DEPEND_UPON += $(UD_SYSTEM_LIBS)

include $(GNUSTEP_MAKEFILES)/library.make
