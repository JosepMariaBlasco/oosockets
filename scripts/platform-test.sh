#!/usr/bin/env bash
# One platform, start to end: gets ooRexx (SourceForge's build for the
# platform, or from SVN), builds oosockets against it, runs every test.
#   scripts/platform-test.sh <build> [trunk|svn] [cmake arguments...]
#   build: SourceForge's platform name (fedora43.x86_64, freebsd14.amd64, ...)
# The tools: scripts/platform-tools.sh.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
build="$1"; version="${2:-trunk}"; shift; [ $# -gt 0 ] && shift
cd "$root"
echo "===== $(uname -srm); $(c++ --version 2>&1 | head -1); $(cmake --version | head -1)"
echo "===== OpenSSL: $(openssl version 2>&1 || echo 'no openssl command')"
home="$(scripts/get-oorexx.sh "$version" "$build" "${OOREXX_DEST:-$root/.oorexx}")"
export PATH="$home/bin:$PATH"
export LD_LIBRARY_PATH="$home/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
rexx -v > /dev/null          # it runs here at all
echo "===== $(rexx -v | head -1); $(rexx -v | grep -i 'addressing')"
# A second loopback address, which Linux has already: the tests of a socket
# on every address (P26) answer a client of it. Where it cannot be added,
# they leave it out.
as_root() { if [ "$(id -u)" = 0 ]; then "$@"; elif command -v sudo > /dev/null; then sudo "$@"; else "$@"; fi; }
case "$(uname -s)" in
  FreeBSD|NetBSD|OpenBSD|DragonFly)
    as_root ifconfig lo0 alias 127.0.0.2 netmask 255.255.255.255 && echo "===== 127.0.0.2 added" || echo "===== no 127.0.0.2" ;;
  SunOS)
    as_root ifconfig lo0 addif 127.0.0.2 netmask 255.0.0.0 up && echo "===== 127.0.0.2 added" || echo "===== no 127.0.0.2" ;;
esac
# A second name for this machine, wronghost.pem's: SNI over DTLS
# (test_sni_over_dtls).
grep -q "other.example" /etc/hosts 2>/dev/null ||
  { echo "127.0.0.1 other.example" | as_root tee -a /etc/hosts > /dev/null && echo "===== other.example added" ||
    echo "===== no other.example"; }
rm -rf build-platform
scripts/get-quickjs.sh        # what runs proxy scripts (src/pac.cpp)
export OOSOCKETS_PAC=1        # and its tests are not to be left out
cmake -S . -B build-platform -DCMAKE_BUILD_TYPE=Release -DOOREXX_HOME="$home" "$@"
cmake --build build-platform
scripts/get-oorexxunit.sh
# OOSOCKETS_GROUPS: only these groups (a system without OpenSSL: not TLS's)
# shellcheck disable=SC2086
scripts/test.sh "$root/build-platform" ${OOSOCKETS_GROUPS:-}
