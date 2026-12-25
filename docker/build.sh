#!/usr/bin/env bash
# Convenience wrapper around secp256k1/Makefile that selects the right
# toolchain triple and CFLAGS for a named target.
#
# The source comes from secp256k1/sources.mk. SOURCE picks one of its
# entries: zkp (the default), which adds the modules embit's Liquid code
# needs, or bitcoin-core. The Makefile downloads the source archive and checks
# its sha256 before it builds.
#
# Output lands at:
#   secp256k1/build/<source>/libsecp256k1_<platform>_<arch>.{so,dll,dylib}
# (the Makefile decides the filename based on PLATFORM and ARCH it sees.)
#
# Each build is compared with the expected hash in secp256k1/sha256/<source>.txt,
# and a mismatch fails the build. A build with extra make arguments (custom
# flags) is not compared, since those change the bytes. After a deliberate
# change to the image or the flags, EMBIT_WRITE_HASHES=1 writes the new hash
# into the file instead; commit the change so reviewers see it.
#
# amd64, windows, and macOS builds are also copied to secp256k1/.libs/, where
# the embit ctypes loader looks first. Linux ARM builds are not: they are for
# another device, and a copy there would replace the build host's library.
#
# Run inside the docker image:
#   docker run --rm -v "$PWD":/embit -v "$PWD/.ccache":/ccache embit-libsecp <target>
#   docker run --rm -e SOURCE=bitcoin-core -v "$PWD":/embit embit-libsecp <target>
#   docker run --rm -e EMBIT_WRITE_HASHES=1 -v "$PWD":/embit embit-libsecp all
#
# Targets:
#   amd64        Native Linux x86_64 build
#   armv7l       Cross-compile for Raspberry Pi 2/3 / armhf
#   aarch64      Cross-compile for arm64 (Pi 4/5, modern ARM Linux)
#   windows      Cross-compile to .dll via mingw-w64
#   macos-arm64  Cross-compile for Apple Silicon Macs via zig
#   macos-x86_64 Cross-compile for Intel Macs via zig
#   all          Build every target above in sequence into
#                secp256k1/build/<source>/ without overwriting secp256k1/.libs/.
#                Individual failures do not abort the run; the script exits
#                non-zero at the end if any target failed, so a single
#                invocation surfaces every broken target at once.
#   --help       Show this message
#
# ARMv6 (Raspberry Pi Zero / Pi 1) targets are not supported by this
# container -- build natively on the device with the existing
# secp256k1/Makefile. See docker/README.md.

set -euo pipefail

SECP_DIR="/embit/secp256k1"

usage() {
    # Print the comment block at the top of this file, without its "# ".
    awk 'NR == 1 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "$0"
}

if [ "$#" -lt 1 ] || [ "$1" = "--help" ] || [ "$1" = "-h" ]; then
    usage
    exit 0
fi

TARGET="$1"
shift || true

# `all` recurses into the script for each supported target. Any extra args
# the caller passed in are forwarded to every per-target invocation. We
# continue past individual failures so a single run shows every broken
# target, then exit non-zero at the end if anything failed.
if [ "${TARGET}" = "all" ]; then
    rc=0
    for t in amd64 armv7l aarch64 windows macos-arm64 macos-x86_64; do
        echo ""
        echo "===== build.sh: ${t} ====="
        EMBIT_SKIP_STAGE=1 "$0" "${t}" "$@" || rc=$?
    done
    exit "${rc}"
fi

if [ ! -d "${SECP_DIR}" ]; then
    echo "ERROR: ${SECP_DIR} not found. Mount the embit repo at /embit:" >&2
    echo "  docker run --rm -v \"\$PWD\":/embit ... <target>" >&2
    exit 1
fi

case "${TARGET}" in
    amd64|x86_64|linux-amd64)
        # Explicit cross-compiler so the produced binary is x86_64 regardless
        # of the container's host architecture. Without this, the build would
        # silently produce an arm64 binary when run on Apple Silicon (Docker
        # Desktop's default linux/arm64 image variant).
        MAKE_ARGS=(
            PLATFORM=linux
            ARCH=x86_64
            "TOOLCHAIN_PREFIX=x86_64-linux-gnu-"
        )
        BUILT_NAME=libsecp256k1_linux_x86_64.so
        ;;
    armv6l|pi-zero|linux-armv6l)
        # Debian's armhf toolchain has no ARMv6 runtime: the startup code and
        # libgcc helpers it links into the library are ARMv7 Thumb-2 whatever
        # -march says, and an ARMv6 CPU faults on them when loading it.
        echo "ERROR: ARMv6 targets (Raspberry Pi Zero / Pi 1) are not built inside this container:" >&2
        echo "       its toolchain links ARMv7 startup code that an ARMv6 CPU cannot run." >&2
        echo "       Build natively on the device: 'cd secp256k1 && make'." >&2
        echo "       See docker/README.md for details." >&2
        exit 1
        ;;
    armv7l|pi-2|linux-armv7l)
        MAKE_ARGS=(
            PLATFORM=linux
            ARCH=armv7l
            "TOOLCHAIN_PREFIX=arm-linux-gnueabihf-"
            "EXTRA_CFLAGS=-march=armv7-a -mfpu=neon-vfpv4 -mfloat-abi=hard"
        )
        BUILT_NAME=libsecp256k1_linux_armv7l.so
        ;;
    aarch64|arm64|linux-aarch64)
        MAKE_ARGS=(
            PLATFORM=linux
            ARCH=aarch64
            "TOOLCHAIN_PREFIX=aarch64-linux-gnu-"
        )
        BUILT_NAME=libsecp256k1_linux_aarch64.so
        ;;
    windows|win|win64|windows-amd64)
        MAKE_ARGS=(CROSS_DLL=1)
        BUILT_NAME=libsecp256k1_windows_amd64.dll
        ;;
    macos-arm64|darwin-arm64)
        # -s strips the symbol table: without it, a temporary path zig uses
        # ends up in the symbols and in the library's UUID, so the hash
        # changes from build to build. macOS 11 is the first release for
        # Apple Silicon; zig's default minimum (13.0) would leave out Macs
        # still on 11 or 12.
        MAKE_ARGS=(
            PLATFORM=darwin
            ARCH=arm64
            "CC=zig cc -target aarch64-macos.11.0"
            "EXTRA_LDFLAGS=-s"
        )
        BUILT_NAME=libsecp256k1_darwin_arm64.dylib
        ;;
    macos-x86_64|darwin-x86_64)
        MAKE_ARGS=(
            PLATFORM=darwin
            ARCH=x86_64
            "CC=zig cc -target x86_64-macos.11.0"
            "EXTRA_LDFLAGS=-s"
        )
        BUILT_NAME=libsecp256k1_darwin_x86_64.dylib
        ;;
    *)
        echo "ERROR: unknown target '${TARGET}'" >&2
        usage >&2
        exit 1
        ;;
esac

cd "${SECP_DIR}"

# Ask the Makefile which source it builds and where the output goes, so the
# names below follow SOURCE however the caller set it.
SOURCE_NAME="$(make -s "${MAKE_ARGS[@]}" "$@" print-SOURCE)"
BUILD_DIR="$(make -s "${MAKE_ARGS[@]}" "$@" print-BUILD_DIR)"
BUILT_PATH="$(make -s "${MAKE_ARGS[@]}" "$@" print-OUTPUT)"
if [ "$(basename "${BUILT_PATH}")" != "${BUILT_NAME}" ]; then
    echo "ERROR: the Makefile would build ${BUILT_PATH}, not ${BUILT_NAME}." >&2
    exit 1
fi

# Remove stale intermediate objects from any previous build that may have
# targeted a different architecture (e.g. an earlier native macOS `make`
# run leaving a Mach-O secp256k1.o behind). Per-target .so/.dll outputs
# in build/<source>/ are preserved so consecutive cross-compile invocations
# don't clobber each other.
rm -f "${BUILD_DIR}"/*.o "${BUILD_DIR}"/*.d

make "${MAKE_ARGS[@]}" "$@"

# Stage only the artifact produced by THIS invocation at the path the embit
# ctypes loader checks first (secp256k1/.libs/). Staging exactly the current
# target's
# output -- rather than globbing every libsecp256k1_*.so/.dll in build/ --
# keeps prior runs' outputs from racing for the staged slot (last-glob-win
# is shell-alphabetical, not what the caller asked for) and ensures the
# staged file matches what the caller actually requested.
if [ ! -f "${SECP_DIR}/${BUILT_PATH}" ]; then
    echo "ERROR: expected ${BUILT_PATH} not found after make. Did the build silently fail?" >&2
    exit 1
fi

# Compare the build with the committed hash. SOURCE=... is the only extra
# make argument that keeps the comparison meaningful.
HASH_FILE="${SECP_DIR}/sha256/${SOURCE_NAME}.txt"
custom_args=0
for arg in "$@"; do
    case "${arg}" in
        SOURCE=*) ;;
        *) custom_args=1 ;;
    esac
done
actual_hash="$(sha256sum "${SECP_DIR}/${BUILT_PATH}" | cut -d' ' -f1)"
expected_hash="$(awk -v f="${BUILT_NAME}" '$2 == f { print $1 }' "${HASH_FILE}" 2>/dev/null || true)"
if [ "${custom_args}" = "1" ]; then
    echo "Not compared with sha256/${SOURCE_NAME}.txt: custom make arguments ($*)."
elif [ "${EMBIT_WRITE_HASHES:-0}" = "1" ]; then
    mkdir -p "$(dirname "${HASH_FILE}")"
    touch "${HASH_FILE}"
    { grep -v "  ${BUILT_NAME}\$" "${HASH_FILE}" || true
      echo "${actual_hash}  ${BUILT_NAME}"
    } | sort -k2 > "${HASH_FILE}.new"
    mv "${HASH_FILE}.new" "${HASH_FILE}"
    echo "Wrote ${actual_hash}  ${BUILT_NAME} to sha256/${SOURCE_NAME}.txt"
elif [ -z "${expected_hash}" ]; then
    echo "ERROR: sha256/${SOURCE_NAME}.txt has no hash for ${BUILT_NAME}." >&2
    exit 3
elif [ "${expected_hash}" != "${actual_hash}" ]; then
    echo "ERROR: ${BUILT_NAME} does not match sha256/${SOURCE_NAME}.txt." >&2
    echo "  expected ${expected_hash}" >&2
    echo "  built    ${actual_hash}" >&2
    echo "  If the image or the flags changed on purpose, rebuild with" >&2
    echo "  EMBIT_WRITE_HASHES=1 and commit the updated file." >&2
    exit 3
else
    echo "Matches sha256/${SOURCE_NAME}.txt: ${actual_hash}  ${BUILT_NAME}"
fi

# ARM builds are for another device: staging one would replace the library
# the build host itself loads.
case "${BUILT_NAME}" in
    *_x86_64.so|*.dll|*.dylib) ;;
    *)
        EMBIT_SKIP_STAGE=1
        echo "Not staged: ${BUILT_NAME} is a cross build, copy it to the device yourself."
        ;;
esac

if [ "${EMBIT_SKIP_STAGE:-0}" != "1" ]; then
    case "${BUILT_NAME}" in
        *.so)  STAGED_NAME=libsecp256k1.so ;;
        *.dll) STAGED_NAME=libsecp256k1.dll ;;
        *.dylib) STAGED_NAME=libsecp256k1.dylib ;;
        *)
            echo "ERROR: unexpected BUILT_NAME '${BUILT_NAME}' (no .so/.dll/.dylib extension)" >&2
            exit 1
            ;;
    esac
    LIBS_DIR="${SECP_DIR}/.libs"
    mkdir -p "${LIBS_DIR}"
    # The staged path may be a symlink into build/, which cp would write through.
    rm -f "${LIBS_DIR}/${STAGED_NAME}"
    cp "${SECP_DIR}/${BUILT_PATH}" "${LIBS_DIR}/${STAGED_NAME}"
    echo "Staged: ${SECP_DIR}/${BUILT_PATH} -> ${LIBS_DIR}/${STAGED_NAME} (source: ${SOURCE_NAME})"
fi

# Surface a brief summary of what was built and where.
echo ""
echo "Built artifacts:"
find "${SECP_DIR}/${BUILD_DIR}" -maxdepth 1 -type f \( -name '*.so' -o -name '*.dll' -o -name '*.dylib' \) -print

if command -v ccache >/dev/null 2>&1; then
    echo ""
    echo "ccache stats:"
    ccache -s | sed 's/^/  /'
fi
