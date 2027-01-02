#!/usr/bin/env bash
# Puts ooSockets into a working copy of ooRexx's main/trunk, as it is meant
# to go into ooRexx (RFE #889; Rony G. Flatscher, the user, 1/12/2026):
#   integration/apply.sh <working copy of main/trunk>
# - src/ (oosockets.cls, pac.cls, http.cls, httpserver.cls, websocket.cls, oosmtp.cls, oosockets.cpp, ossl.h, ossl_decl.h,
#   idna.h, idna_data.h, capture.h, sysproxy.h, digest.h, proxyauth.h) -> extensions/sockets/
# - integration/main-trunk.patch: the library in CMakeLists.txt, and the two
#   files in the Windows installers' lists.
# The sources live in src/ only; the patch has only what changes in ooRexx's
# own files (made with "svn diff" against main/trunk r13721).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
wc="$1"
[ -f "$wc/CMakeLists.txt" ] && [ -d "$wc/extensions/rxsock" ] || { echo "$wc is not ooRexx's main/trunk" >&2; exit 1; }
mkdir -p "$wc/extensions/sockets"
cp "$here/../src/oosockets.cls" "$here/../src/pac.cls" "$here/../src/http.cls" "$here/../src/httpserver.cls" "$here/../src/websocket.cls" "$here/../src/oosmtp.cls" "$here/../src/oosockets.cpp" "$here/../src/ossl.h" "$here/../src/ossl_decl.h" \
   "$here/../src/idna.h" "$here/../src/idna_data.h" "$here/../src/capture.h" "$here/../src/sysproxy.h" "$here/../src/digest.h" "$here/../src/proxyauth.h" \
   "$wc/extensions/sockets/"
# main/trunk r13722 to the renaming had the package as sockets.cls
rm -f "$wc/extensions/sockets/sockets.cls"
if grep -q build_extensions_sockets_dir "$wc/CMakeLists.txt"; then
  echo "main-trunk.patch: already applied" >&2
  for f in CMakeLists.txt platform/windows/install/cpack.nsi platform/windows/install/oorexx.nsi; do
    if grep -q '[^o]sockets\.cls' "$wc/$f"; then
      sed 's/\([^o]\)sockets\.cls/\1oosockets.cls/g' "$wc/$f" > "$wc/$f.new" && mv "$wc/$f.new" "$wc/$f"
      echo "$f: sockets.cls is now oosockets.cls" >&2
    fi
  done
else
  # --binary: on Windows the working copy has CRLF line ends, and so must the patch
  if grep -q $'\r$' "$wc/CMakeLists.txt"; then
    sed 's/\r*$/\r/' "$here/main-trunk.patch" | (cd "$wc" && patch -p0 --binary) >&2
  else
    (cd "$wc" && patch -p0) < "$here/main-trunk.patch" >&2
  fi
fi
# pac.cls (29/12/2026), which runs proxy scripts, goes wherever oosockets.cls does
for f in CMakeLists.txt platform/windows/install/cpack.nsi platform/windows/install/oorexx.nsi; do
  grep -q 'pac\.cls' "$wc/$f" && continue
  awk '{ print } /oosockets\.cls/ && !/^#/ { gsub(/oosockets\.cls      /, "pac.cls            "); gsub(/oosockets\.cls/, "pac.cls"); print }' "$wc/$f" > "$wc/$f.new"
  mv "$wc/$f.new" "$wc/$f"
  echo "$f: pac.cls added" >&2
done
# http.cls, httpserver.cls, websocket.cls and oosmtp.cls, wherever pac.cls is named, while main/trunk does not have them.
for f in CMakeLists.txt platform/windows/install/cpack.nsi platform/windows/install/oorexx.nsi; do
  for new in oosmtp.cls websocket.cls httpserver.cls http.cls; do
    grep -q "pac\.cls" "$wc/$f" && ! grep -q "[^a-z]$new" "$wc/$f" || continue
    awk -v new="$new" '{ print } /pac\.cls/ { sub(/pac\.cls/, new); print }' "$wc/$f" > "$wc/$f.new"
    mv "$wc/$f.new" "$wc/$f"
    echo "$f: $new too" >&2
  done
done
echo "ooSockets is in $wc (extensions/sockets, CMakeLists.txt, platform/windows/install)" >&2
