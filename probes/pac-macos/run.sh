#!/bin/sh
# The table (confine.cpp), then the engine itself under each profile.
cd "$(dirname "$0")" || exit 1
sw_vers -productVersion; uname -m; clang++ --version | head -1
t=$(mktemp -d)
clang++ -std=c++17 -O2 -Wall -fno-builtin -o "$t/confine" confine.cpp || exit 1
for i in 1 2 3; do "$t/confine" none peak; echo; done
../../scripts/get-quickjs.sh
q=../../quickjs
for f in quickjs libregexp libunicode dtoa; do clang -std=c11 -O2 -w -D_GNU_SOURCE -I$q -c $q/$f.c -o "$t/$f.o" || exit 1; done
clang++ -std=c++17 -O2 -DPAC_MODE='"quiet"' -DPAC_LIMIT=0 -I. -I$q ../../src/pac.cpp "$t"/*.o -o "$t/pac" || exit 1
python3 peak.py "$t/pac"
