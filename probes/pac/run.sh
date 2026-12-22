#!/bin/sh
# Builds the helper with each engine and runs every script: see README.md
cd "$(dirname "$0")" || exit 1
PATH="$PATH:/usr/gcc/13/bin:/usr/local/bin:/usr/pkg/bin"
CC=${CC:-}; [ -n "$CC" ] || for c in cc gcc clang gcc-13; do command -v $c > /dev/null 2>&1 && { CC=$c; break; }; done
L="-lm -lpthread"; case $(uname) in SunOS) L="$L -lsocket -lnsl";; esac
echo "PROBE $(uname -srm), $($CC --version 2>&1 | head -1)"
awk 'BEGIN { print "var D = {"; for (i = 1; i <= 20000; i++) printf "\"host%d.example.net\": %d,\n", i, i % 3; print "\"www.example.com\": 5};\nfunction FindProxyForURL(u,h){ return D[h] === 5 ? \"PROXY big:1\" : \"DIRECT\"; }" }' > scripts/07-big.pac
$CC $CFLAGS -O2 -w -D_GNU_SOURCE -D__EXTENSIONS__ parent.c -o parent $L || { echo "RESULT parent does not build"; exit 1; }
for e in quickjs quickjs-ng; do
  q=engines/$e; s="$q/quickjs.c $q/libregexp.c $q/libunicode.c $q/dtoa.c"; [ -f $q/cutils.c ] && s="$s $q/cutils.c"
  rm -f helper
  if ! $CC $CFLAGS -O2 -w -D_GNU_SOURCE -D__EXTENSIONS__ -DCONFIG_VERSION='"x"' -include compat.h -I$q helper.c $s -o helper $L > build.log 2>&1; then
    echo "RESULT $e: DOES NOT BUILD"; head -50 build.log; continue
  fi
  strip helper; echo "RESULT $e: builds, $(wc -c < helper | tr -d ' ') bytes"
  for t in scripts/*.pac; do echo "  $(basename $t): $(./parent $t 1000)"; done
  echo "  opens a file: $(./parent scripts/01-classic.pac 1000 --escape)"
  if [ "$(uname -sm)" = "Linux x86_64" ] && [ "$CFLAGS" != -m32 ]; then
    f=/tmp/oosockets-pac-arch; : > $f; chmod 600 $f
    echo "  an i386 call: $(./parent scripts/01-classic.pac 1000 --i386) mode $(ls -l $f | cut -c1-10)"; rm -f $f
  fi
done
exit 0
