#!/usr/bin/env bash
# Puts ooSockets into a working copy of ooRexx's main/trunk, as it is meant
# to go into ooRexx (RFE #889; Rony G. Flatscher, the user, 1/12/2026):
#   integration/apply.sh <working copy of main/trunk>
# - src/ (sockets.cls, oosockets.cpp, ossl.h, ossl_decl.h) -> extensions/sockets/
# - integration/main-trunk.patch: the library in CMakeLists.txt, and the two
#   files in the Windows installers' lists.
# The sources live in src/ only; the patch has only what changes in ooRexx's
# own files (made with "svn diff" against main/trunk r13721).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
wc="$1"
[ -f "$wc/CMakeLists.txt" ] && [ -d "$wc/extensions/rxsock" ] || { echo "$wc is not ooRexx's main/trunk" >&2; exit 1; }
mkdir -p "$wc/extensions/sockets"
cp "$here/../src/sockets.cls" "$here/../src/oosockets.cpp" "$here/../src/ossl.h" "$here/../src/ossl_decl.h" \
   "$wc/extensions/sockets/"
if grep -q build_extensions_sockets_dir "$wc/CMakeLists.txt"; then
  echo "main-trunk.patch: already applied" >&2
else
  # --binary: on Windows the working copy has CRLF line ends, and so must the patch
  if grep -q $'\r$' "$wc/CMakeLists.txt"; then
    sed 's/\r*$/\r/' "$here/main-trunk.patch" | (cd "$wc" && patch -p0 --binary) >&2
  else
    (cd "$wc" && patch -p0) < "$here/main-trunk.patch" >&2
  fi
fi
echo "ooSockets is in $wc (extensions/sockets, CMakeLists.txt, platform/windows/install)" >&2
