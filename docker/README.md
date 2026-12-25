# Building `libsecp256k1` for `embit` via Docker

`embit`'s ctypes backend wraps the `libsecp256k1` C library. The `embit` Python
package itself ships no compiled binaries -- you have to compile one for your
target platform.

This directory provides a self-contained Docker build environment so you
don't have to install cross-toolchains on your host. It is **not** invoked
automatically by `pip install embit`. Running it is a deliberate manual step
the first time you set up `embit` on a target platform, and again when the pin
in `secp256k1/sources.mk` changes.

See [Reproducibility properties](#reproducibility-properties) below for an
honest summary of what is and isn't pinned today.

## Sources

`secp256k1/sources.mk` names each libsecp256k1 source that the build can use,
with the commit and the sha256 of GitHub's archive of that commit. The Makefile
downloads the archive, checks its hash, and unpacks it into
`secp256k1/source/`, which git ignores. After that the build needs no network
access. Set `SOURCE` to pick one:

| `SOURCE`                 | Repository                      | Use case                                       |
| ------------------------ | ------------------------------- | ---------------------------------------------- |
| `bitcoin-core` (default) | `bitcoin-core/secp256k1`        | Everything except Liquid                       |
| `zkp`                    | `ElementsProject/secp256k1-zkp` | Adds the modules `embit.liquid` needs          |

With the `bitcoin-core` source, the tests that need zkp's modules skip.

## Supported targets

| Target    | Use case                                            |
| --------- | --------------------------------------------------- |
| `amd64`   | Native Linux x86_64 build (CI, desktops, servers)   |
| `armv7l`  | Raspberry Pi 2/3, armhf devices                     |
| `aarch64` | arm64 Linux (Pi 4/5, embedded ARM)                  |
| `windows` | Cross-compile to `.dll` via mingw-w64               |
| `macos-arm64`  | Apple Silicon Macs, via zig (macOS 11 and later)   |
| `macos-x86_64` | Intel Macs, via zig (macOS 11 and later)           |

**macOS libraries come from zig,** a cross-compiler the image pins by version
and sha256. It needs no Apple SDK and lets anyone reproduce the macOS hashes
on Linux. A native build on a Mac (see below) still works, but its bytes
depend on the Mac's Xcode version. The arm64 library carries the ad-hoc code
signature that Apple Silicon requires. CI loads both macOS libraries on macOS
runners and runs the tests with them.

**ARMv6 (Raspberry Pi Zero and Pi 1) is not supported by this image either.**
Debian's `armhf` cross-toolchain is built for ARMv7: the startup code and
`libgcc` helpers it links into every library are Thumb-2 whatever `-march`
says, and an ARMv6 CPU faults on them as soon as the library is loaded. Build
natively on the device (see below), or with a toolchain whose runtime is built
for ARMv6.

## Quick start (Linux / Windows targets)

From the **embit repo root**:

```sh
# Build the image once.
docker build -t embit-libsecp docker/

# Pick a target. Output lands in secp256k1/build/<source>/.
# Pre-create .ccache so Docker doesn't create it owned by root on Linux.
# --user keeps files written into the bind-mounted workspace owned by your
# shell user (essential on Linux hosts; harmless on macOS).
mkdir -p .ccache
docker run --rm \
    --user "$(id -u):$(id -g)" \
    -v "$PWD":/embit \
    -v "$PWD/.ccache":/ccache \
    embit-libsecp armv7l
```

The resulting file is `secp256k1/build/bitcoin-core/libsecp256k1_linux_armv7l.so`.
`build.sh` compares it with the expected hash in
`secp256k1/sha256/bitcoin-core.txt` (see
[Verifying your build](#verifying-your-build)). ARM builds are not staged, because a copy in the build host's tree would replace
the library the host itself loads: copy the file to the device and stage it
there. See the universal staging notes at
[`../secp256k1/README.md`](../secp256k1/README.md#make-embit-find-your-built-library-all-platforms),
including the macOS / Homebrew compatibility note.

For `amd64`, `windows`, and macOS builds the container also stages a copy at
`secp256k1/.libs/libsecp256k1.{so,dll,dylib}` (the path the `embit` ctypes
loader checks first), so on a host of that kind `embit` picks it up with no
further action. Only the latest build of each extension stays staged, so on a
Mac, build your own Mac's target last.

Re-mount `$PWD/.ccache` on subsequent runs to get fast incremental rebuilds
across targets. The container also publishes a `ccache -s` summary at the end
of every build.

## Native builds: ARMv6 and macOS

ARMv6 isn't built inside this container. Build on the Raspberry Pi Zero / Pi 1
itself with `make -C secp256k1`. A Mac can build natively the same way. See
[`../secp256k1/README.md`](../secp256k1/README.md) for the full instructions,
including where to put the resulting library so the loader finds it. CI runs a
native `make` on its macOS runners as a check; the ARMv6 path is not covered by
CI.

## What happens if `libsecp256k1` isn't found

Importing `embit.util.secp256k1` (or any module that depends on it, such as
`embit.ec`) fails fast with `embit.util.secp256k1.Libsecp256k1NotAvailable`
(a subclass of `ImportError`) and a message describing how to build or install
the library and pointing at this directory. It's a build/setup error -- fix it
by producing a `libsecp256k1` binary with this container (or building natively
per [`../secp256k1/README.md`](../secp256k1/README.md)) and staging it where
the loader will find it.

## ccache (optional, local-dev only)

The image installs `ccache` and wires symlinks for every cross-toolchain so
the Makefile's `$(TOOLCHAIN_PREFIX)gcc` invocation transparently caches all
compiles. **CI doesn't use it** -- libsecp256k1 compiles in seconds, so the
overhead of plumbing a third-party action through CI isn't worth the tiny
speedup. Local devs iterating across multiple ARM targets in succession do
benefit; mount a host directory at `/ccache` to persist the cache between
container runs:

```sh
mkdir -p .ccache
docker run --rm \
    --user "$(id -u):$(id -g)" \
    -v "$PWD":/embit \
    -v "$PWD/.ccache":/ccache \
    embit-libsecp armv7l
```

A `ccache -s` summary prints at the end of each build when `/ccache` is
mounted. Without the mount, ccache still runs inside the container but its
state is thrown away.

## Reproducibility properties

This build environment is fully pinned. A clean rebuild today vs. one a
year from now produces the same toolchain bits and the same libsecp256k1
artifact, provided the maintainer hasn't deliberately bumped one of the
inputs below.

**Verified cross-host:** CI (`ubuntu-latest`, linux/amd64) and Apple Silicon
(linux/amd64 via Docker Desktop QEMU emulation) produce byte-identical
binaries for the four Linux and Windows targets from the same inputs. The
macOS targets have been checked for identical output across clean builds on
one linux/amd64 host; CI compares every build with the committed hashes. The `FROM
--platform=linux/amd64` directive in the Dockerfile is what pins host
architecture for the build; without it, gcc-on-arm64 vs gcc-on-amd64
embed slightly different metadata (BuildID, debug info) and the hashes
diverge for the amd64/aarch64/windows targets. Consumers on non-amd64
hosts pay a one-time QEMU emulation cost at build time in exchange for
this guarantee.

**Pinned in this Dockerfile and in `secp256k1/sources.mk`:**
- **The libsecp256k1 source:** each entry in `secp256k1/sources.mk` gives a
  full commit ID and the sha256 of GitHub's archive of that commit. The
  Makefile refuses an archive whose hash differs.
- **zig:** pinned by version and by the sha256 of ziglang.org's tarball.
- **Debian base image** -- pinned by digest
  (`debian:bookworm-slim@sha256:...`). Same digest in → same root
  filesystem at the `FROM` step.
- **apt package resolution** -- pinned via
  [`snapshot.debian.org`](https://snapshot.debian.org/). The
  `DEBIAN_SNAPSHOT` build arg (default in the Dockerfile) points apt at
  a frozen archive snapshot from a specific datetime, so every
  `apt-get install <name>` resolves to the same version on every run.

**Trade-off you should know about:** snapshot pinning means automatic
security updates from Debian are **not** picked up. Bumping the
`DEBIAN_SNAPSHOT` arg or the base-image digest is a deliberate maintainer
action. For a transient build container that processes a hash-checked
source tree and exits, this trade-off is the right call -- there's no
persistent attack surface that auto-updates would protect. But if the
project's threat model ever expands, it's worth revisiting.

**Not in scope of "reproducible" for this image:**
- **Native macOS builds** done outside this container (per
  [`../secp256k1/README.md`](../secp256k1/README.md)) depend on whatever
  Xcode CLT, host clang, and Homebrew packages are present. They're fine
  for personal use on a Mac; they're not a path to shipping the same
  binary to multiple consumers.
- **Container layer SHA stability.** Different Docker daemons / BuildKit
  versions can produce slightly different layer hashes for the same
  inputs (timestamp metadata, etc.). The *contents* are reproducible;
  the image's own SHA may vary. Distribute by content hash of the
  produced `.so` if you need to verify across consumers.

### Verifying your build

The expected hash of every target is committed in `secp256k1/sha256/`, one
file per source in `sha256sum` format. `build.sh` compares each build with its
line and fails on a mismatch. CI builds every target for both sources and
fails the same way. So when a change to the image, the flags, or the source
changes a hash, the same commit has to update these files.

To check your own build:

```sh
# Every target uses an explicit cross-compiler inside the container, so the
# produced binary's architecture is fully decoupled from the host. No
# --platform flags needed. --user keeps files written into the
# bind-mounted workspace owned by your shell user. `all` is a pseudo-target
# that builds every supported arch in sequence into secp256k1/build/<source>/
# without overwriting secp256k1/.libs/.
docker build -t embit-libsecp docker/
docker run --rm --user "$(id -u):$(id -g)" \
    -v "$PWD":/embit embit-libsecp all

# build.sh has already compared each file. To check again by hand:
cd secp256k1/build/bitcoin-core && sha256sum -c ../../sha256/bitcoin-core.txt
```

`build.sh` skips the comparison for a build with extra make arguments, because
custom flags such as `OPT=-Os` change the bytes.

Each CI run also publishes a `SHA256SUMS` file for each source, both as a
workflow step summary and inside the workflow artifact `libsecp256k1-<source>`,
next to the libraries. Its header records the embit commit, the source
repository and commit, the Debian base image digest, the `DEBIAN_SNAPSHOT`
value, and the zig version.

If a hash diverges, something in your build inputs differs from the committed
recipe. Check `docker/Dockerfile` and `secp256k1/sources.mk` against the
header in CI's `SHA256SUMS`.

### Bumping the snapshot

When you want to refresh:

```sh
# Pick a recent date from https://snapshot.debian.org/archive/debian/
# (any YYYYMMDDTHHMMSSZ that resolves -- apt follows the internal redirect).
docker build --build-arg DEBIAN_SNAPSHOT=20260901T000000Z -t embit-libsecp docker/
```

If a new version is going into the repo as the default, bump
`ARG DEBIAN_SNAPSHOT=...` in the [Dockerfile](./Dockerfile) directly. A new
snapshot can bring a new compiler, so rebuild every target for both sources
with `EMBIT_WRITE_HASHES=1`, which rewrites the lines in `secp256k1/sha256/`,
and commit the result:

```sh
for source in bitcoin-core zkp; do
    docker run --rm --user "$(id -u):$(id -g)" -e SOURCE="$source" \
        -e EMBIT_WRITE_HASHES=1 -v "$PWD":/embit embit-libsecp all
done
```

Also bump the base image digest at the same time if you want Debian's
filesystem updates too:

```sh
docker pull --platform=linux/amd64 debian:bookworm-slim
docker inspect --format='{{index .RepoDigests 0}}' debian:bookworm-slim
```

### Moving to another libsecp256k1 commit

Change the commit and the sha256 in `secp256k1/sources.mk`. The sha256 is the
hash of `https://github.com/<REPO>/archive/<COMMIT>.tar.gz`. Use a full commit
ID, not a tag: GitHub's archive of a tag has a differently named top folder,
so its bytes differ. Then rebuild with `EMBIT_WRITE_HASHES=1` as above.

## Troubleshooting

- **`does not match sha256/<source>.txt`:** your build differs from the
  committed recipe. Rebuild from a clean image; if the inputs changed on
  purpose, update the hashes as described in
  [Bumping the snapshot](#bumping-the-snapshot).
- **`computed checksum did NOT match` from the Makefile:** the downloaded
  archive is not the one `secp256k1/sources.mk` names. Delete it from
  `secp256k1/source/` and build again.
- **`Permission denied` creating `secp256k1/build` with rootless Docker:**
  leave out `--user`. Rootless Docker already maps the container's root user to
  your own user.
- **Slow incremental builds** -- make sure `$PWD/.ccache` is mounted at
  `/ccache` and writable. The first run primes the cache; subsequent runs
  should report a high hit rate from `ccache -s`.
