#!/usr/bin/env bash
# Checks src/ossl_decl.h, oosockets' own declarations of OpenSSL 3, against
# OpenSSL's headers (which only this check needs: libssl-dev or the like).
#   scripts/check-ossl-decl.sh [compiler flags, e.g. -m32 or -I/opt/openssl/include]
# 1. Every function and type: declared again after OpenSSL's own
#    declaration; a difference is a compile error.
# 2. Every constant, and ERR_GET_REASON: the values printed by a program
#    built with OpenSSL's headers and by one built with ours are the same.
# The other macros of ossl_decl.h are OpenSSL's, over those functions and
# constants; the tests exercise each.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
decl="$here/../src/ossl_decl.h"
cxx="${CXX:-c++}"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT

real='#include <openssl/ssl.h>
#include <openssl/err.h>
#include <openssl/x509v3.h>
#include <openssl/pem.h>
#include <openssl/pkcs12.h>
#include <openssl/hmac.h>
#include <openssl/rand.h>
#include <openssl/ocsp.h>'

{ echo "$real"; echo '#define OOSOCKETS_OSSL_CHECK 1'; echo "#include \"$decl\""; } > "$tmp/functions.cpp"
"$cxx" -std=c++11 -Wall -Wextra -Werror "$@" -fsyntax-only "$tmp/functions.cpp"

# The object-like macros of the header (a name, then a value).
names="$(sed -n 's/^#define \([A-Za-z_][A-Za-z0-9_]*\) \{1,\}[^ ].*$/\1/p' "$decl" | grep -v '^OOSOCKETS_')"
[ "$(echo "$names" | wc -l)" -ge 50 ] || { echo "too few constants found in ossl_decl.h" >&2; exit 1; }
body() {
  echo '#include <cstdio>'; echo 'int main() {'
  for n in $names; do echo "  printf(\"$n %llu\\n\", (unsigned long long)($n));"; done
  for e in 0 1 0x7FFFFF 0x800000 0x0A000086 0x11800071 0x80000000 0x80000068 0xFFFFFFFF; do
    echo "  printf(\"ERR_GET_REASON($e) %d\\n\", ERR_GET_REASON(${e}UL));"
  done
  echo '  return 0;'; echo '}'
}
{ echo "$real"; body; } > "$tmp/theirs.cpp"
{ echo "#include \"$decl\""; body; } > "$tmp/ours.cpp"
"$cxx" -std=c++11 "$@" -o "$tmp/theirs" "$tmp/theirs.cpp"
"$cxx" -std=c++11 "$@" -o "$tmp/ours" "$tmp/ours.cpp"
"$tmp/theirs" > "$tmp/theirs.txt"; "$tmp/ours" > "$tmp/ours.txt"
if ! diff "$tmp/theirs.txt" "$tmp/ours.txt" >&2; then
  echo "ossl_decl.h differs from OpenSSL's headers (above: theirs <, ours >)" >&2; exit 1
fi
echo "ossl_decl.h: the functions and $(echo "$names" | wc -l) constants agree with OpenSSL $(echo '#include <openssl/opensslv.h>
OPENSSL_VERSION_STR' | "$cxx" "$@" -E -x c++ - | tail -1 | tr -d '"')"
