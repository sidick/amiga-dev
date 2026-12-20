#!/bin/sh
# Prints exactly what's pinned into the current tree's image, read straight
# from the Dockerfile rather than hand-copied into the README (which would
# just go stale the next time a pin moves).
set -eu
cd "$(dirname "$0")/.."

grep -E '^ARG (BEBBO_AMIGA_GCC_COMMIT|BEBBO_MODULES_DATE|GCC6_VERSION|LHA_COMMIT|GENCRC_COMMIT|COPPERLINE_VERSION|AMITOOLS_VERSION)=' Dockerfile | awk '!seen[$0]++'
grep -hoE '^FROM ubuntu:[^ ]+' Dockerfile | sort -u
grep -E '^(AMISSL|CODESETS)_VERSION=' sdks/*.sh
