# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.8.2+seedsigner.1] - 2026-12-25

SeedSigner's fork of 0.8.2, on the `seedsigner-0.8.2` branch of
`kdmukAI-bot/embit`. The bindings still call 0.8.2's libsecp256k1 API, so the
library must come from the 2021 sources this fork pins.

### Removed

- Remove the pure-Python secp256k1 fallback. Importing a module that needs
  libsecp256k1 without it raises `Libsecp256k1NotAvailable` (embit PR #135).
- Remove the `secp256k1-zkp` submodule.

### Added

- Add a Docker build environment for libsecp256k1 (embit PR #135), with the
  later fixes from embit's `hardened` branch: no live Debian sources beside
  the snapshot, no armv6l target, and safer staging.
- Add `secp256k1/sources.mk`, which pins each libsecp256k1 source by full
  commit ID and by the sha256 of GitHub's archive of that commit. The
  Makefile downloads the archive and checks it before every unpack.
- Add a `SOURCE` build option: plain `bitcoin-core/secp256k1` at `1758a92`
  (the default) or `secp256k1-zkp` at `d9560e0`, which adds the modules
  `embit.liquid` needs.
- Build macOS arm64 and x86_64 libraries in the Docker image with a pinned
  zig.
- Commit the expected hash of every Docker-built library in
  `secp256k1/sha256/`. `docker/build.sh` and CI fail on a mismatch.
- Run the tests in CI with the hash-checked libraries on Linux x86_64 and
  arm64, macOS arm64 and x86_64, and Windows x86_64.

### Fixed

- Declare the ctypes argument types as libsecp256k1 does, taken from embit's
  `hardened` branch (commits `2f7c9e0` and `3e96aab`):
  - `ecdsa_recoverable_signature_serialize_compact` wrote the recovery id, a C
    `int`, into a one-byte buffer.
  - `ecdh` and `ecdsa_signature_normalize` passed the context, a pointer, as a
    C `int`. On 64-bit Windows `ecdh` raised `OverflowError` (embit issue
    #177).
  - `ec_pubkey_parse`, `ecdsa_signature_parse_der`, and the Liquid range proof
    functions declared their `size_t` arguments as `int`, `unsigned int`, or
  `uint64_t`.
  - The optional modules catch only `AttributeError`, so a bad declaration
    raises instead of leaving a function undeclared.

### Changed

- Move the repo-local library path the loader checks first from
  `secp256k1/secp256k1-zkp/.libs/` to `secp256k1/.libs/`.
- Set the package version, which 0.8.2 left at 0.8.1.

## [0.8.2] - 2026-08-08

### Changed

- Align PSBT version parsing and serialization with BIP 174 and BIP 370 across
  `PSBT` and `PSBTView`.

## [0.8.1] - 2026-06-01

### Added

- Add support for Taproot key spend signature in PSBT - `PSBT_IN_TAP_KEY_SIG`.
- Add miniscript boolean literal support for `0` and `1`.
- Add GitHub Actions CI for Python 3.10, 3.11, 3.12, and 3.13.
- Add release hardening workflows for package verification, dependency review,
  CodeQL scanning, release SBOM generation, and PyPI Trusted Publisher
  publishing.
- Add package inspection and artifact verification tools.
- Add `SECURITY.md`, `RELEASING.md`, `CODEOWNERS`, and package content policy
  documentation.
- Add hashed development constraints, `poetry.lock`, Ruff configuration, and
  updated development tooling.

### Changed

- Declare CPython support as Python 3.10+ in package metadata.
- Update secp256k1 ctypes backend discovery to prefer repo-local build outputs,
  then system `libsecp256k1`, then system `secp256k1`, then the legacy in-tree
  `src/embit/util/prebuilt` path.
- Use pure-Python fallbacks for optional secp256k1 modules when the loaded
  ctypes library does not expose the required symbols.
- Make BIP39 mnemonic validation stricter by rejecting leading spaces, trailing
  spaces, double spaces, newline-separated words, phrases shorter than 12 words,
  and phrases longer than 24 words.
- Enforce BIP39 entropy length of 16 to 32 bytes, in multiples of 4.
- Change several invalid input paths from `assert` checks to explicit
  `ValueError` or `embit`-specific exceptions.
- Use deterministic insertion order when collecting PSBT signing derivations and
  derived keypairs, making signing output reproducible.
- Update README and docs to describe pure Python artifacts, optional ctypes
  backend lookup, package inspection, security reporting, and release process.

### Fixed

- Fix descriptor parser offset handling for `tr(...)`, `sh(wsh(...))`,
  `wsh(...)`, `sh(wpkh(...))`, `wpkh(...)`, `pkh(...)`, and `sh(...)`.
- Fix descriptor and miniscript branch counting.
- Fix miniscript `t:` wrapper validation so it only accepts `V` fragments.
- Fix MicroPython test source path precedence so local sources are preferred.
- Fix the MicroPython-style unittest shim so `assertRaises(...) as exc` stores
  the caught exception.
- Fix CPython import discrimination so the repo-local `secp256k1/` build
  directory is not accidentally treated as an empty module.

### Removed

- Remove bundled native `libsecp256k1` binaries from package artifacts.
- Remove native libraries, `.pth` files, startup hook files, nested
  distributions, and unexpected metadata payloads from allowed package contents.

### Security

- Harden release artifacts to verify that no native binaries, install-time
  hooks, `.pth` files, nested distributions, or unexpected metadata payloads are
  shipped.
- Add dependency review gating for newly added dependencies.
- Add CodeQL scanning for Python and GitHub Actions workflows.
- Add release checksums, SBOM generation, and build provenance attestations.

### Compatibility

- CPython users now need Python 3.10 or newer.
- Users who need the ctypes backend must provide a compatible system
  `libsecp256k1`; otherwise `embit` falls back to pure Python where possible.
- Liquid and ZKP operations still require a secp256k1 library exposing the
  required ZKP symbols.
- Applications that accepted BIP39 phrases with extra whitespace or newline
  separators should normalize input before passing it to `embit`.
- Some invalid inputs now raise `ValueError` or `embit`-specific errors instead
  of `AssertionError`.
