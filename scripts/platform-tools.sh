#!/bin/sh
# Installs what scripts/platform-test.sh needs, with the system's package
# manager (run as root): a C++ compiler, CMake, bash, curl, unzip, and
# OpenSSL 3 with its command (to run the TLS tests, not to build).
#   scripts/platform-tools.sh [svn]     svn: also what building ooRexx needs
set -e
svn="${1:-}"
# The package manager's output only if it fails (it says why).
log="${TMPDIR:-/tmp}/platform-tools.log"
quiet() { "$@" > "$log" 2>&1 || { st=$?; tail -40 "$log" >&2; exit $st; }; }
if command -v apt-get > /dev/null 2>&1; then
  DEBIAN_FRONTEND=noninteractive; export DEBIAN_FRONTEND
  quiet apt-get update -qq
  quiet apt-get install -y -qq g++ cmake make bash curl unzip ca-certificates openssl \
    ${svn:+subversion libncurses-dev}
elif command -v dnf > /dev/null 2>&1; then
  quiet dnf install -y -q gcc-c++ cmake make bash curl unzip ca-certificates openssl findutils diffutils \
    ${svn:+subversion ncurses-devel}
elif command -v zypper > /dev/null 2>&1; then
  # --force-resolution: ncurses-devel may want another libncurses6 than the image's
  quiet zypper -n --gpg-auto-import-keys refresh
  quiet zypper -n install --force-resolution gcc-c++ cmake make bash curl unzip ca-certificates openssl-3 libopenssl3 findutils gzip \
    ${svn:+subversion ncurses-devel}
elif command -v pacman > /dev/null 2>&1; then
  quiet pacman -Syu --noconfirm --needed gcc cmake make bash curl unzip ca-certificates openssl \
    ${svn:+subversion ncurses}
elif [ "$(uname -s)" = FreeBSD ]; then
  quiet pkg install -y cmake bash curl unzip ca_root_nss ${svn:+subversion}
elif [ "$(uname -s)" = DragonFly ]; then
  # (the system's own SSL is LibreSSL)
  quiet pkg install -y cmake bash curl unzip ca_root_nss openssl ${svn:+subversion}
elif [ "$(uname -s)" = OpenBSD ]; then
  # %: any version of that branch (the system's own SSL is LibreSSL)
  quiet pkg_add -I cmake bash curl unzip-- openssl%3.5 ${svn:+subversion}
elif [ "$(uname -s)" = NetBSD ]; then
  PATH="/usr/pkg/bin:/usr/pkg/sbin:$PATH" quiet pkgin -y install cmake bash curl unzip mozilla-rootcerts-openssl \
    ${svn:+subversion-base}
elif [ "$(uname -s)" = SunOS ]; then
  pkg install -q --accept gcc-13 cmake bash curl unzip ${svn:+subversion} > /dev/null \
    || pkg install -q --accept developer/gcc developer/build/cmake ${svn:+developer/versioning/subversion} > /dev/null || true
else
  echo "no known package manager here" >&2; exit 1
fi
