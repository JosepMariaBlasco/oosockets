#!/usr/bin/env bash
# Gets an ooRexx to build and test against.
#   scripts/get-oorexx.sh <version> <build> <dest>
#   version: "trunk" (or "svn"): main/trunk at its newest revision, or
#            OOREXX_REV's (scripts/oorexx-version.sh), checked out from
#            SourceForge's SVN and built here (needs svn, or python3 in its
#            place: scripts/svn-fetch.py; cmake and a C++ compiler; Linux, also ncurses' headers; Windows, the MSVC
#            environment, as from vcvars64.bat). Not SourceForge's builds:
#            it keeps only its five newest (the family's rule, 7/12/2026);
#            "intree": as svn, with ooSockets put into ooRexx's tree first
#            (integration/apply.sh), so that ooRexx's own build makes and
#            installs the library and oosockets.cls;
#            "latest": the newest 5.3.0 beta portable build SourceForge has
#            for this platform, or trunk if that build is older than trunk's
#            revision; or "5.2.0" (these two: the workflow "Stress")
#   While integration/messages/r<revision> exists (the messages ooSockets
#   adds to rexxmsg.xml, not in SVN yet), any revision whose messages are
#   still that one's is built with those files copied over it.
#   build:   SourceForge's platform name, e.g. ubuntu2204.x86_64,
#            macos.arm64.x86_64, windows.x86_64 (for trunk, only a name)
# Prints the ooRexx home directory (with bin/, lib/, include/), and nothing
# else on stdout.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
version="$1"; build="$2"; dest="$3"
. "$here/oorexx-version.sh"
intree=""

# ooRexx has had ooSockets in its own tree since main/trunk r13722: its
# builds carry their oosockets library and oosockets.cls. The tests are of
# this working copy, so they go (not for intree, which tests ooRexx's own):
# on Windows LoadLibrary looks in rexx.exe's directory before PATH, and the
# tests would load ooRexx's DLL (found on r13807, 4/12/2026).
own_only() {
  [ -n "$intree" ] && return 0
  # (lib64: where a build from SVN installs its libraries on Fedora and
  # CentOS; there rexx finds them by its RPATH, before LD_LIBRARY_PATH:
  # CentOS Stream 10 loaded ooRexx's own library, 6/12/2026.)
  rm -f "$1"/bin/oosockets.cls "$1"/bin/pac.cls "$1"/bin/oosockets.dll "$1"/lib/oosockets.lib \
        "$1"/lib/liboosockets.* "$1"/lib64/liboosockets.* "$1"/bin/liboosockets.* 2>/dev/null || true
}

# ooSockets' own messages, while SVN does not have them: the files that
# scripts/add-messages.py made are copied over a tree whose rexxmsg.xml only
# lacks ours. One that has them is left as it is; one whose messages have
# changed otherwise needs the files made again (31/12/2026: trunk moves on
# while a branch waits).
own_messages() {
  local src="$1" ours="" name mine theirs
  for name in "$here"/../integration/messages/r*/; do [ -d "$name" ] && ours="$name"; done
  [ -n "$ours" ] || return 0
  mine="${ours}interpreter/messages/rexxmsg.xml"; theirs="$src/interpreter/messages/rexxmsg.xml"
  name="$(sed -n 's|.*<SymbolicName>\(.*\)</SymbolicName>.*|\1|p' "$here/../integration/messages/new-messages.xml" | head -1)"
  grep -q "<SymbolicName>$name</SymbolicName>" "$theirs" && return 0
  if [ -n "$(comm -23 <(tr -d '\r' < "$theirs" | sort) <(tr -d '\r' < "$mine" | sort))" ]; then
    echo "ooRexx's messages have changed since $ours: run scripts/add-messages.py again" >&2; exit 1
  fi
  echo "ooRexx: with ooSockets' new messages ($(basename "$ours"))" >&2
  cp -R "$ours." "$src/"
}

# trunk: checked out (not exported, so that the build knows its revision
# and "rexx -v" says it, and the Rexx Parser that ships with ooRexx loads),
# built, installed in the portable builds' layout.
from_svn() {
  local rev="$OOREXX_REV" src="$dest/src-r$OOREXX_REV" bld="$dest/build-r$OOREXX_REV"
  local home="$dest/oorexx-5.3.0-$OOREXX_REV.$build-svn${intree:+-intree}"
  src="$src${intree:+-intree}"; bld="$bld${intree:+-intree}"
  local extra=() prefix="$home"
  if [ -x "$home/bin/rexx" ] || [ -f "$home/bin/rexx.exe" ]; then own_only "$home"; echo "$home"; return; fi
  mkdir -p "$dest"
  echo "ooRexx: main/trunk r$rev from SourceForge's SVN, built for $build" >&2
  # No svn client (the CI's Macs): the files over HTTP, and the revision told
  # to the build, which cannot ask a working copy for it.
  if ! command -v svn > /dev/null; then
    "$here/svn-fetch.py" main/trunk "$rev" "$src" || exit 1
    extra+=("-DORX_BLD_LVL=$rev")
  else for i in 1 2 3; do
    svn checkout -q -r "$rev" "https://svn.code.sf.net/p/oorexx/code-0/main/trunk" "$src" >&2 && break
    echo "svn checkout failed ($i), retrying" >&2; svn cleanup "$src" >&2 2>/dev/null || true; sleep 10
  done; fi
  [ -f "$src/CMakeLists.txt" ] || { echo "no ooRexx source from SVN" >&2; exit 1; }
  [ -z "$intree" ] || "$here/../integration/apply.sh" "$src"
  # The messages ooSockets adds to rexxmsg.xml, while SVN does not have them
  # (scripts/add-messages.py made these files for this revision).
  own_messages "$src"
  case "$(uname -s)" in
    Darwin) extra+=(-DBUILD_OSX_UNIVERSAL_BINARIES=ON) ;;
    # OpenIndiana's make (dmake) takes no "-j 4": GNU make's
    SunOS) if command -v gmake > /dev/null; then extra+=(-DCMAKE_MAKE_PROGRAM="$(command -v gmake)"); fi ;;
    MINGW*|MSYS*|CYGWIN*) extra+=(-G "NMake Makefiles"); prefix="$dest/install-r$rev" ;;
  esac
  # OOREXX_CMAKE_FLAGS: more arguments for ooRexx's own build (32 bit on a
  # 64-bit Linux: "-DCMAKE_C_FLAGS=-m32 -DCMAKE_CXX_FLAGS=-m32").
  # shellcheck disable=SC2206
  extra+=(${OOREXX_CMAKE_FLAGS:-})
  # Rony's check of bug #2207: a patch for ooRexx itself
  if [ -n "${OOREXX_PATCH:-}" ]; then
    for f in $(sed -n 's#^+++ b/\([^[:space:]]*\).*#\1#p' "$OOREXX_PATCH"); do tr -d '\r' < "$src/$f" > "$src/$f.lf" && mv "$src/$f.lf" "$src/$f"; done
    patch -p1 -d "$src" < "$OOREXX_PATCH" >&2 || exit 1
  fi
  cmake -S "$src" -B "$bld" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$prefix" "${extra[@]}" > "$dest/cmake-r$rev.log" 2>&1 \
    || { tail -40 "$dest/cmake-r$rev.log" >&2; exit 1; }
  cmake --build "$bld" --config Release --parallel 4 > "$dest/build-r$rev.log" 2>&1 \
    || { grep -i -B2 -A5 'error' "$dest/build-r$rev.log" | head -100 >&2; tail -20 "$dest/build-r$rev.log" >&2; exit 1; }
  cmake --install "$bld" --config Release > "$dest/install-r$rev.log" 2>&1 \
    || { tail -40 "$dest/install-r$rev.log" >&2; exit 1; }
  case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*)
      # Windows installs everything at the root and the headers and import
      # libraries in api/; the portable builds have bin/, lib/, include/.
      mkdir -p "$home/bin" "$home/lib" "$home/include"
      find "$prefix" -maxdepth 1 -type f -exec cp {} "$home/bin/" \;
      cp "$prefix"/api/*.lib "$home/lib/"
      cp "$prefix"/api/*.h "$home/include/" ;;
  esac
  rm -rf "$bld"
  own_only "$home"
  echo "$home"
}

# SourceForge's portable build of a revision, unpacked in $dest: prints its
# home, or fails if SourceForge has no such build.
portable() {
  local rev="$1" name="oorexx-5.3.0-$1.$build-portable-release"
  local url="https://downloads.sourceforge.net/project/oorexx/oorexx/5.3.0beta/portable/$name.zip"
  if [ -x "$dest/$name/bin/rexx" ] || [ -f "$dest/$name/bin/rexx.exe" ]; then own_only "$dest/$name"; echo "$dest/$name"; return 0; fi
  # A build that does not exist is a 404, at once; then no retries.
  curl -fsSIL --retry 3 -o /dev/null "$url" 2>/dev/null || return 1
  download "$url" "$name" && own_only "$dest/$name" && echo "$dest/$name"
}

download() {
  local url="$1" name="$2" zip
  mkdir -p "$dest"
  zip="$dest/$name.zip"
  # SourceForge's mirrors cut a transfer now and then: try again.
  for i in 1 2 3 4 5; do
    curl -fsSL --retry 3 -o "$zip" "$url" && break
    echo "download failed ($i), retrying" >&2; sleep 5
  done
  [ -s "$zip" ] || return 1
  if command -v 7z > /dev/null 2>&1; then
    7z x -y -o"$dest" "$zip" > /dev/null
  else
    unzip -qo "$zip" -d "$dest"
  fi
  rm -f "$zip"
}

case "$version" in
  trunk|svn) from_svn; exit 0 ;;
  intree) intree=yes; from_svn; exit 0 ;;
  latest)
    rev="$(curl -fsSL --retry 3 "https://sourceforge.net/projects/oorexx/files/oorexx/5.3.0beta/portable/" \
           | grep -o "oorexx-5\.3\.0-[0-9]*\.$build-portable-release\.zip" \
           | sed 's/^oorexx-5\.3\.0-\([0-9]*\)\..*/\1/' | sort -n | tail -1)" || rev=""
    if [ -z "$rev" ] || [ "$rev" -lt "$OOREXX_REV" ]; then
      echo "ooRexx 5.3.0 beta: the newest build for $build is r${rev:-none}, older than r$OOREXX_REV: trunk instead" >&2
      from_svn; exit 0
    fi
    echo "ooRexx 5.3.0 beta, the newest build for $build: r$rev" >&2
    portable "$rev" || { echo "no download of r$rev for $build" >&2; exit 1; }
    exit 0 ;;
  5.2.0)
    name="oorexx-5.2.0-13156.$build-portable-release"
    download "https://downloads.sourceforge.net/project/oorexx/oorexx/5.2.0/portable/$name.zip" "$name" \
      || { echo "no download of 5.2.0 for $build" >&2; exit 1; }
    own_only "$dest/$name"; echo "$dest/$name" ;;
  *) echo "unknown ooRexx version: $version" >&2; exit 1 ;;
esac
