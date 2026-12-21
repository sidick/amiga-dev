#!/bin/sh
# Writes MANIFEST.txt for a toolchain build: the commit of amiga-gcc and of
# every module it cloned, and the SHA-256 of every SDK archive it downloaded,
# so a binary can be tied to the exact source it was built from. Run from the
# amiga-gcc checkout, before its build and download directories are removed.
#   write-manifest.sh <amiga-gcc url> <output file>
set -eu
url="${1:?usage: write-manifest.sh <amiga-gcc url> <output file>}"
out="${2:?usage: write-manifest.sh <amiga-gcc url> <output file>}"

{
  echo "# <name> <origin url> <commit>"
  echo "amiga-gcc $url $(git rev-parse HEAD)"
  for d in projects/*/; do
    [ -e "$d/.git" ] || continue
    echo "$(basename "$d") $(git -C "$d" remote get-url origin) $(git -C "$d" rev-parse HEAD)"
  done
  echo "# downloaded SDK archives: download <sha256> <file>"
  if [ -d download ]; then
    (cd download && sha256sum -- * 2>/dev/null) | sed 's/^/download /'
  fi
} > "$out"
