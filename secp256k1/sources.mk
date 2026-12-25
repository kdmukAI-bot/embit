# The libsecp256k1 sources the Makefile can build. SOURCE picks one:
#   make SOURCE=bitcoin-core   (the default in this fork)
#   make SOURCE=zkp            (adds the modules embit's Liquid code needs)
#
# The build downloads https://github.com/<REPO>/archive/<COMMIT>.tar.gz and
# checks its sha256 against <SHA256> before unpacking it. Pin full commit IDs,
# not tags: GitHub's archive of a tag names its top folder after the tag, so
# its bytes differ from the archive of the same commit.
#
# Other builds read this file too. SeedSigner OS checks that its own
# libsecp256k1 package builds the same bitcoin-core/secp256k1 commit and hash.

# bitcoin-core/secp256k1 at 2021-06-09: the newest bitcoin-core commit in the
# zkp pin below. embit 0.8.2's bindings use this era's API.
BITCOIN_CORE_REPO   = bitcoin-core/secp256k1
BITCOIN_CORE_COMMIT = 1758a92ffd896af533b142707e9892ea6e15e5db
BITCOIN_CORE_SHA256 = 0d40f94233fab6f21abe983dd97314d55a3b726fb363724a3cd885a9e1bbf86a

# ElementsProject/secp256k1-zkp: the commit embit 0.8.2 pinned as a submodule.
ZKP_REPO   = ElementsProject/secp256k1-zkp
ZKP_COMMIT = d9560e0af78d9059bba0c4845a310387abfa4e5e
ZKP_SHA256 = 32089181f72a9be53c4d16b020d466e99004aa0f07331002e02b4ecfec6022cf
