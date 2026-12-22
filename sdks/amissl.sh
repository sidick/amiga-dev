#!/bin/sh
# AmiSSL SDK (headers, fd/sfd, link libraries). Needed by amiauth.
#
# Held on the 5.x line deliberately: a program built against the 6.x SDK
# needs AmiSSL 6 installed on the user's machine, so moving this is a
# decision for the consuming project, not a routine pin bump.
# renovate: datasource=github-releases depName=jens-maus/amissl allowedVersions=/^5\./
AMISSL_VERSION=5.27
AMISSL_SHA256=5003bef8c5930354d16b0ce7196d71b2811891c42fad38a9238c5ce4098ad42a

. "$(dirname "$0")/lib.sh"

echo "Installing AmiSSL ${AMISSL_VERSION} SDK into ${prefix}"
fetch_lha \
  "https://github.com/jens-maus/amissl/releases/download/${AMISSL_VERSION}/AmiSSL-${AMISSL_VERSION}-SDK.lha" \
  "$AMISSL_SHA256" amissl
install_tree amissl/AmiSSL/Developer/include include
install_tree amissl/AmiSSL/Developer/fd lib/fd
install_tree amissl/AmiSSL/Developer/sfd lib/sfd
install_tree amissl/AmiSSL/Developer/lib/AmigaOS3 lib
