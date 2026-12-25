# The libsecp256k1 sources the Makefile can build. SOURCE picks one:
#   make SOURCE=zkp            (the default; adds the modules embit.liquid needs)
#   make SOURCE=bitcoin-core   (everything except Liquid)
#
# The build downloads https://github.com/<REPO>/archive/<COMMIT>.tar.gz and
# checks its sha256 against <SHA256> before unpacking it. Pin full commit IDs,
# not tags: GitHub's archive of a tag names its top folder after the tag, so
# its bytes differ from the archive of the same commit.
#
# Other builds can read this file too, to check that they build the same
# libsecp256k1 commit and archive as embit's own build and tests.

# ElementsProject/secp256k1-zkp, for embit.liquid.
ZKP_REPO   = ElementsProject/secp256k1-zkp
ZKP_COMMIT = a2c9ab39ce6125a707bba7a69aac66da275b344e
ZKP_SHA256 = d7cf31e50a726df998c7767745a0c93644672fca5458bb8473dde7de1992dfea

# bitcoin-core/secp256k1 v0.8.0. The commit, not the tag: see above.
BITCOIN_CORE_REPO   = bitcoin-core/secp256k1
BITCOIN_CORE_COMMIT = 6e2c8bc4ecdc6e71dbe7a368f360d8d453ce435d
BITCOIN_CORE_SHA256 = 3fe9fd705f4fdf2fe90d6e04b6c1fedd7e8f244a119315886f6468f52c2dfc33
