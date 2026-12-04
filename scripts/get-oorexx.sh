#!/usr/bin/env bash
# Gets an ooRexx to build and test against.
#   scripts/get-oorexx.sh <version> <build> <dest>
#   version: "trunk": main/trunk at the revision in scripts/oorexx-version.sh,
#            SourceForge's 5.3.0 beta portable build of it; if SourceForge
#            has none for this platform (its build machine has been down
#            before), checked out from SourceForge's SVN and built here,
#            unless OOREXX_SVN_FALLBACK=no (then exit status 3);
#            "svn": that revision from SVN, always (needs svn, cmake and a
#            C++ compiler; Linux, also ncurses' headers; Windows, the MSVC
#            environment, as from vcvars64.bat);
#            "intree": as svn, with ooSockets put into ooRexx's tree first
#            (integration/apply.sh), so that ooRexx's own build makes and
#            installs the library and oosockets.cls;
#            "latest": the newest 5.3.0 beta portable build SourceForge has
#            for this platform (builds appear there as trunk moves, platform
#            by platform), or trunk if that build is older than our
#            revision; or "5.2.0"
#   While integration/messages/r<revision> exists (the messages ooSockets
#   adds to rexxmsg.xml, not in SVN yet), trunk and svn build that revision
#   from SVN with those files copied over it: SourceForge's builds lack them.
#   build:   SourceForge's platform name, e.g. ubuntu2204.x86_64,
#            macos.arm64.x86_64, windows.x86_64 (for trunk, only a name)
# Prints the ooRexx home directory (with bin/, lib/, include/), and nothing
# else on stdout.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
version="$1"; build="$2"; dest="$3"
. "$here/oorexx-version.sh"
# Probes only: another revision, and files copied over its checkout.
OOREXX_REV="${OOREXX_REV_FORCE:-$OOREXX_REV}"
intree=""

# ooRexx has had ooSockets in its own tree since main/trunk r13722: its
# builds carry their oosockets library and oosockets.cls. The tests are of
# this working copy, so they go (not for intree, which tests ooRexx's own):
# on Windows LoadLibrary looks in rexx.exe's directory before PATH, and the
# tests would load ooRexx's DLL (found on r13807, 4/12/2026).
own_only() {
  [ -n "$intree" ] && return 0
  # probes that run ooRexx's own test suite keep them (its sockets tests use them)
  [ -n "${OOREXX_KEEP_OOSOCKETS:-}" ] && return 0
  rm -f "$1"/bin/oosockets.cls "$1"/bin/oosockets.dll "$1"/lib/oosockets.lib \
        "$1"/lib/liboosockets.* "$1"/bin/liboosockets.* 2>/dev/null || true
}

# trunk: checked out (not exported, so that the build knows its revision
# and "rexx -v" says it), built, installed in the portable builds' layout.
from_svn() {
  local rev="$OOREXX_REV" src="$dest/src-r$OOREXX_REV" bld="$dest/build-r$OOREXX_REV"
  local home="$dest/oorexx-5.3.0-$OOREXX_REV.$build-svn${intree:+-intree}"
  src="$src${intree:+-intree}"; bld="$bld${intree:+-intree}"
  local extra=() prefix="$home"
  if [ -x "$home/bin/rexx" ] || [ -f "$home/bin/rexx.exe" ]; then own_only "$home"; echo "$home"; return; fi
  mkdir -p "$dest"
  echo "ooRexx: main/trunk r$rev from SourceForge's SVN, built for $build" >&2
  for i in 1 2 3; do
    svn checkout -q -r "$rev" "https://svn.code.sf.net/p/oorexx/code-0/main/trunk" "$src" >&2 && break
    echo "svn checkout failed ($i), retrying" >&2; svn cleanup "$src" >&2 2>/dev/null || true; sleep 10
  done
  [ -f "$src/CMakeLists.txt" ] || { echo "no ooRexx source from SVN" >&2; exit 1; }
  [ -z "$intree" ] || "$here/../integration/apply.sh" "$src"
  if [ -n "${OOREXX_OVERLAY:-}" ]; then
    echo "ooRexx: with $OOREXX_OVERLAY copied over it" >&2
    cp -R "$OOREXX_OVERLAY/." "$src/"
  fi
  # The messages ooSockets adds to rexxmsg.xml, while SVN does not have them
  # (scripts/add-messages.py made these files for this revision).
  if [ -d "$here/../integration/messages/r$rev" ]; then
    echo "ooRexx: with ooSockets' new messages (integration/messages/r$rev)" >&2
    cp -R "$here/../integration/messages/r$rev/." "$src/"
  fi
  case "$(uname -s)" in
    Darwin) extra=(-DBUILD_OSX_UNIVERSAL_BINARIES=ON) ;;
    # OpenIndiana's make (dmake) takes no "-j 4": GNU make's
    SunOS) if command -v gmake > /dev/null; then extra=(-DCMAKE_MAKE_PROGRAM="$(command -v gmake)"); fi ;;
    MINGW*|MSYS*|CYGWIN*) extra=(-G "NMake Makefiles"); prefix="$dest/install-r$rev" ;;
  esac
  # OOREXX_CMAKE_FLAGS: more arguments for ooRexx's own build (32 bit on a
  # 64-bit Linux: "-DCMAKE_C_FLAGS=-m32 -DCMAKE_CXX_FLAGS=-m32").
  # shellcheck disable=SC2206
  extra+=(${OOREXX_CMAKE_FLAGS:-})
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

# trunk: SourceForge's build of our revision, else SVN's.
from_family() {
  # SourceForge's builds lack the messages ooSockets adds: SVN's, with them.
  if [ ! -d "$here/../integration/messages/r$OOREXX_REV" ] && portable "$OOREXX_REV"; then
    echo "ooRexx 5.3.0 beta r$OOREXX_REV, SourceForge's build for $build" >&2; return
  fi
  if [ "${OOREXX_SVN_FALLBACK:-yes}" = no ]; then
    echo "SourceForge has no build of r$OOREXX_REV for $build" >&2; exit 3
  fi
  echo "SourceForge has no build of r$OOREXX_REV for $build: from SVN instead" >&2
  from_svn
}

case "$version" in
  trunk) from_family; exit 0 ;;
  svn) from_svn; exit 0 ;;
  intree) intree=yes; from_svn; exit 0 ;;
  latest)
    rev="$(curl -fsSL --retry 3 "https://sourceforge.net/projects/oorexx/files/oorexx/5.3.0beta/portable/" \
           | grep -o "oorexx-5\.3\.0-[0-9]*\.$build-portable-release\.zip" \
           | sed 's/^oorexx-5\.3\.0-\([0-9]*\)\..*/\1/' | sort -n | tail -1)" || rev=""
    if [ -z "$rev" ] || [ "$rev" -lt "$OOREXX_REV" ]; then
      echo "ooRexx 5.3.0 beta: the newest build for $build is r${rev:-none}, older than r$OOREXX_REV: trunk instead" >&2
      from_family; exit 0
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
