CROSS_DLL ?= 0
TARGET = libsecp256k1
ifeq ($(CROSS_DLL),1)
PLATFORM = windows
ARCH = amd64
else ifeq ($(OS),Windows_NT)
PLATFORM = windows
ARCH = amd64
else
PLATFORM = $(shell uname -s | tr A-Z a-z)
ARCH = $(shell uname -m)
endif

# Sources: sources.mk names each libsecp256k1 source with its commit and
# archive hash. SOURCE picks one. zkp adds the modules embit.liquid needs;
# bitcoin-core/secp256k1 covers everything else.
include sources.mk
SOURCE ?= zkp

ifeq ($(SOURCE),zkp)
SOURCE_REPO = $(ZKP_REPO)
SOURCE_COMMIT = $(ZKP_COMMIT)
SOURCE_SHA256 = $(ZKP_SHA256)
else ifeq ($(SOURCE),bitcoin-core)
SOURCE_REPO = $(BITCOIN_CORE_REPO)
SOURCE_COMMIT = $(BITCOIN_CORE_COMMIT)
SOURCE_SHA256 = $(BITCOIN_CORE_SHA256)
else
$(error SOURCE must be zkp or bitcoin-core, not "$(SOURCE)")
endif

# Paths: the archive and its unpacked tree are named after the commit, so a
# change of pin never reuses an old tree.
SOURCE_DIR = source
ARCHIVE = $(SOURCE_DIR)/$(SOURCE)-$(SOURCE_COMMIT).tar.gz
LIB_DIR = $(SOURCE_DIR)/$(SOURCE)-$(SOURCE_COMMIT)
BUILD_DIR = build/$(SOURCE)

# Tools
ifeq ($(PLATFORM),windows)
TOOLCHAIN_PREFIX ?= x86_64-w64-mingw32-
else
TOOLCHAIN_PREFIX ?=
endif

CC := $(TOOLCHAIN_PREFIX)gcc
ifeq ($(OS),Windows_NT)
MKDIR_P = mkdir
RM_R = rmdir /s /q
else
MKDIR_P = mkdir -p
RM_R = rm -rf
endif

CURL ?= curl -fsSL --retry 3
# sha256sum on Linux; macOS has shasum instead.
SHA256SUM ?= $(shell command -v sha256sum >/dev/null 2>&1 && echo sha256sum || echo shasum -a 256)

# C sources
C_SOURCES = $(addprefix $(LIB_DIR)/src/,\
	secp256k1.c \
	precomputed_ecmult.c \
	precomputed_ecmult_gen.c \
	)

# C includes
C_INCLUDES =  \
	$(LIB_DIR) \
	$(LIB_DIR)/src

# Precomputed tables for verification (ECMULT_WINDOW_SIZE) and for signing
# (COMB_BLOCKS, COMB_TEETH). Both default to the smallest ones, so that this
# stays a configuration the flash-limited devices embit runs on can share.
ECMULT_WINDOW_SIZE ?= 4
COMB_BLOCKS ?= 2
COMB_TEETH ?= 5

# C defines: the modules embit binds, and the table sizes
C_DEFS =  \
	ENABLE_MODULE_ECDH=1 \
	ENABLE_MODULE_RECOVERY=1 \
	ENABLE_MODULE_EXTRAKEYS=1 \
	ENABLE_MODULE_SCHNORRSIG=1 \
	ECMULT_WINDOW_SIZE=$(ECMULT_WINDOW_SIZE) \
	COMB_BLOCKS=$(COMB_BLOCKS) \
	COMB_TEETH=$(COMB_TEETH)

ifeq ($(SOURCE),zkp)
C_DEFS +=  \
	ENABLE_MODULE_GENERATOR=1 \
	ENABLE_MODULE_RANGEPROOF=1 \
	ENABLE_MODULE_SURJECTIONPROOF=1
endif

ifeq ($(PLATFORM),windows)
C_DEFS += _WIN32 SECP256K1_DLL_EXPORT
endif

# OPT=-Os trades speed for about half the code size; EXTRA_CFLAGS takes
# target flags such as -march without replacing the flags below.
# EXTRA_LDFLAGS does the same for the link.
OPT ?= -O2
EXTRA_CFLAGS ?=
EXTRA_LDFLAGS ?=

OBJS := $(addprefix $(BUILD_DIR)/,$(notdir $(C_SOURCES:.c=.o)))

DEPS := $(OBJS:.o=.d)

ifeq ($(PLATFORM),windows)
CFLAGS = $(OPT) -std=c99 -MMD -MP -Werror -Wno-unused-function \
	$(addprefix -I,$(C_INCLUDES)) $(addprefix -D,$(C_DEFS)) $(EXTRA_CFLAGS)
else
CFLAGS = -fPIC $(OPT) -MMD -MP -Werror -Wno-unused-function \
	$(addprefix -I,$(C_INCLUDES)) $(addprefix -D,$(C_DEFS)) $(EXTRA_CFLAGS)
endif

ifeq ($(PLATFORM),windows)
# --no-insert-timestamp keeps the PE32 COFF header's timestamp at 0 so
# successive builds of the same source produce byte-identical .dll files.
# Without it, mingw-w64 fills the slot with wall-clock time and the hash
# changes on every build.
LDFLAGS = -shared -s \
	-Wl,--subsystem,windows,--no-insert-timestamp,--out-implib,$(BUILD_DIR)/$(TARGET).a
EXT = .dll
else ifeq ($(PLATFORM),darwin)
LDFLAGS = -dynamiclib
EXT = .dylib
else
LDFLAGS = -shared
EXT = .so
endif

OUTPUT = $(BUILD_DIR)/$(TARGET)_$(PLATFORM)_$(ARCH)$(EXT)

.DEFAULT_GOAL := $(OUTPUT)

$(OUTPUT): $(OBJS) Makefile
	$(CC) $(OBJS) -o $@ $(LDFLAGS) $(EXTRA_LDFLAGS)

# Every object depends on the unpacked tree, so the source is fetched first.
$(BUILD_DIR)/%.o: $(LIB_DIR)/src/%.c $(LIB_DIR)/src/secp256k1.c Makefile sources.mk | $(BUILD_DIR)
	$(CC) $(CFLAGS) -c $< -o $@

$(BUILD_DIR):
	$(MKDIR_P) "$(BUILD_DIR)"

# fetch downloads the source archive and unpacks it. The build runs it first
# when the source is missing; after that the build needs no network access.
fetch: $(LIB_DIR)/src/secp256k1.c

$(ARCHIVE):
	$(MKDIR_P) "$(SOURCE_DIR)"
	$(CURL) -o "$@.part" "https://github.com/$(SOURCE_REPO)/archive/$(SOURCE_COMMIT).tar.gz"
	echo "$(SOURCE_SHA256)  $@.part" | $(SHA256SUM) -c -
	mv "$@.part" "$@"

# The archive's hash is checked again before every unpack, in case the
# downloaded file changed since. The other source files come out of the same
# unpack.
$(LIB_DIR)/src/secp256k1.c: $(ARCHIVE)
	echo "$(SOURCE_SHA256)  $(ARCHIVE)" | $(SHA256SUM) -c -
	$(RM_R) "$(LIB_DIR)" "$(LIB_DIR).part"
	$(MKDIR_P) "$(LIB_DIR).part"
	tar -xzf "$(ARCHIVE)" -C "$(LIB_DIR).part" --strip-components=1
	mv "$(LIB_DIR).part" "$(LIB_DIR)"
	touch "$@"

$(LIB_DIR)/src/precomputed_ecmult.c $(LIB_DIR)/src/precomputed_ecmult_gen.c: $(LIB_DIR)/src/secp256k1.c

# print-VAR shows a variable's value, e.g. `make -s print-OUTPUT`.
print-%:
	@echo '$($*)'

.PHONY: fetch clean distclean

clean:
	$(RM_R) "build"

distclean: clean
	$(RM_R) "$(SOURCE_DIR)"

-include $(DEPS)
