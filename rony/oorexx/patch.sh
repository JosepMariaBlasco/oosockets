#!/usr/bin/env bash
# patch.sh <ooRexx's main/trunk> uninit|own ...: our changes of ooRexx itself, put into its source; what they are against this revision -> $RONY_OUT/*.diff
here="$(cd "$(dirname "$0")" && pwd)"; wc="$1"; shift
for w in "$@"; do
  rm -rf "$wc.before"; mkdir "$wc.before"; cp -R "$wc/interpreter" "$wc.before/"
  if grep -q $'\r$' "$wc/CMakeLists.txt"; then sed 's/\r*$/\r/' "$here/$w.diff" | (cd "$wc" && patch -p0 --binary) || exit 1
  else (cd "$wc" && patch -p0) < "$here/$w.diff" || exit 1; fi
  find "$wc/interpreter" -name '*.orig' -exec rm {} \;
  (cd "$wc.before" && diff -ru interpreter "$wc/interpreter") | tr -d '\r' | sed -e "s|^+++ $wc/|+++ |" -e '/^diff /d' > "${RONY_OUT:-/tmp}/$w-now.diff"
  rm -rf "$wc.before"
done
