#!/bin/sh
# Shared helpers for the per-SDK install scripts in this directory. Sourced,
# not executed: each sdks/<name>.sh sets its own pins, sources this, and
# calls the helpers below. Only for SDKs the toolchains' own `make all-sdk`
# doesn't cover - see sdks/install-all.sh.
set -eu

prefix="${1:?usage: $(basename "$0") <toolchain prefix, e.g. /opt/amiga-6.5.0b>}"
target="${prefix}/m68k-amigaos"
[ -d "$target" ] || { echo "$(basename "$0"): no toolchain at ${prefix}" >&2; exit 1; }

# The toolchain build installs its own lha into the prefix; nothing else in
# the builder stage provides one.
PATH="${prefix}/bin:${PATH}"

workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT

# fetch_lha <url> <sha256> <dir>: download, verify, and unpack into
# ${workdir}/<dir>. The checksum is not optional - an archive that doesn't
# match is never unpacked.
fetch_lha() {
  archive="${workdir}/$(basename "$1")"
  curl -LfsS --retry 3 -o "$archive" "$1"
  echo "$2  $archive" | sha256sum --check --strict --quiet
  mkdir -p "${workdir}/$3"
  (cd "${workdir}/$3" && lha xq "$archive")
}

# install_tree <source dir under workdir> <destination dir under target>
install_tree() {
  mkdir -p "${target}/$2"
  cp -R "${workdir}/$1/." "${target}/$2/"
}
