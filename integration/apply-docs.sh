#!/usr/bin/env bash
# Puts ooSockets' chapter into a working copy of ooRexx's docs/trunk, in the
# Rexx Extensions Library Reference (rexxextensions):
#   integration/apply-docs.sh <working copy of docs/trunk>
# doc/rexxextensions/en-US/: socketscls.xml, images/sockets.ebnf and the
# diagrams images/sockets/*.svg (drawn from it with
# docs/trunk/tools/RailRoadDiagrams/ebnf2svg.rex --out sockets sockets.ebnf);
# and the chapter included in rexxextensions.xml, after logicalwrapper.xml.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
wc="$1"
book="$wc/rexxextensions/en-US"
[ -f "$book/rexxextensions.xml" ] || { echo "$wc is not ooRexx's docs/trunk" >&2; exit 1; }
src="$here/../doc/rexxextensions/en-US"
mkdir -p "$book/images/sockets"
cp "$src/socketscls.xml" "$book/"
cp "$src/images/sockets.ebnf" "$book/images/"
cp "$src"/images/sockets/*.svg "$book/images/sockets/"
if ! grep -q 'href="socketscls.xml"' "$book/rexxextensions.xml"; then
  awk '{ print } /href="logicalwrapper.xml"/ {
         print "\t<xi:include href=\"socketscls.xml\" xmlns:xi=\"http://www.w3.org/2001/XInclude\" />" }' \
      "$book/rexxextensions.xml" > "$book/rexxextensions.xml.new"
  mv "$book/rexxextensions.xml.new" "$book/rexxextensions.xml"
fi
grep -q 'href="socketscls.xml"' "$book/rexxextensions.xml" || { echo "the chapter was not included" >&2; exit 1; }
echo "ooSockets' chapter is in $book" >&2
