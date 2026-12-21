#!/bin/sh
# Prints exactly what's pinned into the current tree's image, read straight
# from the Dockerfile rather than hand-copied into the README (which would
# just go stale the next time a pin moves).
set -eu
cd "$(dirname "$0")/.."

grep -E '^ARG (BEBBO_AMIGA_GCC_COMMIT|GCC6_VERSION|GCC16_RELEASE_TAG|GCC16_VERSION|LHA_COMMIT|GENCRC_COMMIT|COPPERLINE_VERSION|AMITOOLS_VERSION)=' Dockerfile | awk '!seen[$0]++'
grep -hoE "^FROM (ubuntu|ghcr.io)[^ ]+" Dockerfile | sort -u
grep -E '^(AMISSL|CODESETS)_VERSION=' sdks/*.sh
awk '!/^#/ && NF {print "module " $1 " " $3}' pins/gcc6-modules.txt
