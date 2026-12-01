#!/bin/sh
# Installs what scripts/platform-test.sh needs, with the system's package
# manager (run as root): a C++ compiler, CMake, bash, curl, unzip, and
# OpenSSL 3 with its command (to run the TLS tests, not to build).
#   scripts/platform-tools.sh [svn]     svn: also what building ooRexx needs
set -e
svn="${1:-}"
if command -v apt-get > /dev/null 2>&1; then
  apt-get update -qq
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq g++ cmake make bash curl unzip ca-certificates openssl \
    ${svn:+subversion libncurses-dev} > /dev/null
elif command -v dnf > /dev/null 2>&1; then
  dnf install -y -q gcc-c++ cmake make bash curl unzip ca-certificates openssl findutils diffutils \
    ${svn:+subversion ncurses-devel} > /dev/null
elif command -v zypper > /dev/null 2>&1; then
  zypper -q -n install gcc-c++ cmake make bash curl unzip ca-certificates openssl-3 libopenssl3 findutils gzip \
    ${svn:+subversion ncurses-devel} > /dev/null
elif command -v pacman > /dev/null 2>&1; then
  pacman -Syu --noconfirm --needed gcc cmake make bash curl unzip ca-certificates openssl \
    ${svn:+subversion ncurses} > /dev/null
elif [ "$(uname -s)" = FreeBSD ]; then
  pkg install -y cmake bash curl unzip ca_root_nss ${svn:+subversion} > /dev/null
elif [ "$(uname -s)" = NetBSD ]; then
  PATH="/usr/pkg/bin:/usr/pkg/sbin:$PATH" pkgin -y install cmake bash curl unzip mozilla-rootcerts-openssl \
    ${svn:+subversion-base} > /dev/null
elif [ "$(uname -s)" = SunOS ]; then
  pkg install -q --accept gcc-13 cmake bash curl unzip ${svn:+subversion} > /dev/null \
    || pkg install -q --accept developer/gcc developer/build/cmake ${svn:+developer/versioning/subversion} > /dev/null || true
else
  echo "no known package manager here" >&2; exit 1
fi
