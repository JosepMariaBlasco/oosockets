#!/bin/sh
# The JavaScript engine of src/pac.cpp, QuickJS-ng's release, into quickjs/:
# only the files that are compiled, and its licence, unchanged. Not in this
# repository while ooRexx's developers have not said whether it may be in
# ooRexx's tree (Rony, 22/12/2026).
set -e
LC_ALL=C; export LC_ALL
cd "$(dirname "$0")/.."
version=0.19.0                                   # and the commit of its tag
commit=1be9d97be830a174ac53ff64fa3d819d264c62df
t=$(mktemp -d "${TMPDIR:-/tmp}/quickjs.XXXXXX"); trap 'rm -rf "$t"' EXIT
curl -fsSL --retry 3 "https://codeload.github.com/quickjs-ng/quickjs/tar.gz/$commit" -o "$t/q.tgz"
# (Solaris' tar complains of the archive's own header, and ends with 1)
(cd "$t" && gzip -dc q.tgz | tar xf - 2> /dev/null) || true
mkdir -p quickjs
for f in LICENSE quickjs.c quickjs.h quickjs-atom.h quickjs-opcode.h quickjs-c-atomics.h libregexp.c libregexp.h \
         libregexp-opcode.h libunicode.c libunicode.h libunicode-table.h dtoa.c dtoa.h cutils.h list.h \
         builtin-array-fromasync.h builtin-iterator-zip.h builtin-iterator-zip-keyed.h; do
  cp "$t/quickjs-$commit/$f" quickjs/
done
sum=$(cat quickjs/*.c quickjs/*.h | cksum | cut -d' ' -f1,2)
[ "$sum" = "2432793628 2886900" ] || { echo "quickjs/ is not what it was: $sum" >&2; exit 1; }
cat > quickjs/VERSION.txt <<END
QuickJS-ng $version (https://github.com/quickjs-ng/quickjs, commit $commit).

The files here are the release's, unchanged; its licence is in LICENSE. Only
those that ooSockets' program oosockets-pac (../pac.cpp) needs are here. For a
new version, put its files of the same names in their place, and its number and
commit here.
END
echo "QuickJS-ng $version in quickjs/"
