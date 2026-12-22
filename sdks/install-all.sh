#!/bin/sh
# Installs every SDK in this directory into one toolchain prefix. Run once
# per compiler, after that compiler's own `make all all-sdk` - the NDK and
# the standard SDKs (MUI, P96, AHI, ...) come from there, since that step
# generates inlines and stubs with the matching compiler's own sfdc. This
# directory is only for what that doesn't cover: one script per SDK, each
# taking the prefix as its only argument and carrying its own version and
# checksum pins.
set -eu

prefix="${1:?usage: install-all.sh <toolchain prefix, e.g. /opt/amiga-6.5.0b>}"
here="$(dirname "$0")"

for sdk in "$here"/*.sh; do
  case "$(basename "$sdk")" in
    lib.sh|install-all.sh) continue ;;
  esac
  sh "$sdk" "$prefix"
done
