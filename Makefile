# Building: export MOZ_FETCHES_DIR=/builds/worker/fetches
# Building: export INCLUDE=".:$MOZ_FETCHES_DIR/vs/VC/Tools/MSVC/14.50.35717/atlmfc/include:$MOZ_FETCHES_DIR/vs/VC/Tools/MSVC/14.50.35717/include"
# Building: make BITS=32
CC       = clang-cl
BITS	 ?= 64
LD       = lld-link -DLL
RC       = llvm-rc
RCFLAGS  = -nologo -D "_UNICODE" -D "UNICODE" -FO
CFLAGS   = -O2
LIBPATH  =

ifeq ($(BITS),32)
CFLAGS      += --target=i686-pc-windows-msvc
PROFDATA    = merged32.profdata
RUNTIME_DIR = $(shell echo `$(CC) -clang:--print-runtime-dir --target=i686-pc-windows-msvc`)
else
PROFDATA    = merged64.profdata
RUNTIME_DIR = $(shell echo `$(CC) -clang:--print-runtime-dir`)
endif

ifeq ($(INCLUDE),)
$(error You must define the INCLUDE environment variable for cross-compilation. example: \
  export INCLUDE=".:$(MOZ_FETCHES_DIR)/vs/VC/Tools/MSVC/$(cl_version)/atlmfc/include:$(MOZ_FETCHES_DIR)/vs/VC/Tools/MSVC/$(cl_version)/include")
endif

ifeq ($(APP_DEBUG), 1)
CFLAGS += -D_LOGDEBUG
endif

CFLAGS += -fms-compatibility-version=19.51

ifneq ($(MOZ_FETCHES_DIR),)

CFLAGS += -Xclang -ivfsoverlay -Xclang $(MOZ_FETCHES_DIR)/vs/overlay.yaml -MD
CFLAGS += -flto=thin -guard:cf -Xclang -MP
CFLAGS += -D_CRT_SECURE_NO_WARNINGS -DWINVER=0x0600 -D_WIN32_IE=0x0800 -DINITGUID
CFLAGS += -I"$(MOZ_FETCHES_DIR)/vs/Windows Kits/10/Include/$(sdk_version)/shared" \
          -I"$(MOZ_FETCHES_DIR)/vs/Windows Kits/10/Include/$(sdk_version)/um" \
          -I"$(MOZ_FETCHES_DIR)/vs/Windows Kits/10/Include/$(sdk_version)/ucrt"

CFLAGS += -Wno-nonportable-include-path \
          -Wno-pragma-pack \
          -Wno-unknown-pragmas \
          -Wno-ignored-pragma-intrinsic \
          -Wno-microsoft-anon-tag \
          -Wno-macro-redefined \
          -Wno-ignored-attributes \
          -Wno-missing-prototype-for-cc

ifeq ($(BITS),32)
LIBPATH += -libpath:"$(MOZ_FETCHES_DIR)/vs/VC/Tools/MSVC/$(cl_version)/atlmfc/lib/x86"
LIBPATH += -libpath:"$(MOZ_FETCHES_DIR)/vs/VC/Tools/MSVC/$(cl_version)/lib/x86"
LIBPATH += -libpath:"$(MOZ_FETCHES_DIR)/vs/Windows Kits/10/Lib/$(sdk_version)/um/x86"
LIBPATH += -libpath:"$(MOZ_FETCHES_DIR)/vs/Windows Kits/10/Lib/$(sdk_version)/ucrt/x86"
else
LIBPATH += -libpath:"$(MOZ_FETCHES_DIR)/vs/VC/Tools/MSVC/$(cl_version)/atlmfc/lib/x64"
LIBPATH += -libpath:"$(MOZ_FETCHES_DIR)/vs/VC/Tools/MSVC/$(cl_version)/lib/x64"
LIBPATH += -libpath:"$(MOZ_FETCHES_DIR)/vs/Windows Kits/10/Lib/$(sdk_version)/um/x64"
LIBPATH += -libpath:"$(MOZ_FETCHES_DIR)/vs/Windows Kits/10/Lib/$(sdk_version)/ucrt/x64"
endif
else
$(error You must define the MOZ_FETCHES_DIR environment variable)
endif

ifeq ($(PGO_GEN), 1)
CFLAGS  += -clang:-fprofile-generate -mllvm -pgo-temporal-instrumentation -mllvm -enable-name-compression=false
LIBPATH += -libpath:$(RUNTIME_DIR)
else ifeq ($(PGO_USE), 1)
CFLAGS  += -clang:-fprofile-use="$(MOZ_FETCHES_DIR)/$(PROFDATA)"
endif

MD       = mkdir -p
SRC      = src
SUB_DIR  = $(SRC)/minhook
SUBMK    = $(MAKE) -C $(SUB_DIR)
DEP      = .dep
OBJECTS  = $(DEP)/portable.o $(DEP)/general.o $(DEP)/bosskey.o $(DEP)/set_env.o \
           $(DEP)/ini_parser.o $(DEP)/resource.o

OUT1     = $(DISTDIR)/minhook.lib
MIN_INC  = $(SRC)/minhook/include
DISTDIR  = Release$(BITS)
CFLAGS   += -I$(MIN_INC) -I$(SRC)

EXEC     = \
    @echo Starting Compile... \
    $(shell $(MD) $(DISTDIR) 2>/dev/null) \
    $(shell $(MD) $(DEP) 2>/dev/null) \

OUT      = $(DISTDIR)/FoxNest.dll
DEPLIBS  = kernel32.lib user32.lib shlwapi.lib shell32.lib ole32.lib oleaut32.lib
LDFLAGS  += $(OUT1) -OPT:REF,ICF -guard:cf,nolongjmp -mllvm:-mcpu=nocona $(LIBPATH) $(DEPLIBS)

ifeq ($(BITS),32)
LDFLAGS += -machine:X86
else
LDFLAGS += -machine:X64
endif

all                   : $(OUT1) $(OUT)
$(OUT1)               : $(SUB_DIR)/Makefile
	$(call SUBMK)
$(OUT)                : $(OBJECTS) $(OUT1)
	$(LD) -out:$@ $(OBJECTS) $(LDFLAGS)
$(DEP)/portable.o     : $(SRC)/portable.c $(SRC)/general.h $(SRC)/bosskey.h $(SRC)/set_env.h
	$(call EXEC)
	$(CC) $(CFLAGS) -c $< -o $@
$(DEP)/general.o      : $(SRC)/general.c $(SRC)/general.h
	$(CC) $(CFLAGS) -c $< -o $@
$(DEP)/bosskey.o      : $(SRC)/bosskey.c $(SRC)/bosskey.h $(SRC)/general.h
	$(CC) $(CFLAGS) -c $< -o $@
$(DEP)/set_env.o      : $(SRC)/set_env.c $(SRC)/set_env.h $(SRC)/general.h
	$(CC) $(CFLAGS) -c $< -o $@
$(DEP)/ini_parser.o   : $(SRC)/ini_parser.c $(SRC)/ini_parser.h $(SRC)/general.h
	$(CC) $(CFLAGS) -c $< -o $@
$(DEP)/resource.o     : $(SRC)/resource.rc
	$(RC) $< $(RCFLAGS) $@

.PHONY                : clean
clean                 :
	-rm -rf $(DISTDIR) $(DEP) *.pdb
