#!/bin/sh
# One .tar.xz per repository (amiga-gcc and each module) at the commit the
# toolchain was built from, for publishing next to the image. Run from the
# amiga-gcc checkout. The archives are of the committed tree, so they match
# the manifest's commits and exclude local edits made during the build.
#   archive-sources.sh <output dir> <name prefix, e.g. gcc-6.5.0b>
set -eu
out="${1:?usage: archive-sources.sh <output dir> <name prefix>}"
prefix="${2:?usage: archive-sources.sh <output dir> <name prefix>}"

mkdir -p "$out"
git archive --format=tar --prefix=amiga-gcc/ HEAD | xz -T0 > "$out/$prefix-amiga-gcc.tar.xz"
for d in projects/*/; do
  [ -e "$d/.git" ] || continue
  n=$(basename "$d")
  git -C "$d" archive --format=tar --prefix="$n/" HEAD | xz -T0 > "$out/$prefix-$n.tar.xz"
done
