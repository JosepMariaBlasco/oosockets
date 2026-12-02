#!/usr/bin/env bash
# ooSockets is part of ooRexx (since 1/12/2026: main/trunk r13722, test/trunk
# r13723, docs/trunk r13724), and ooRexx's SVN is the original. The files
# here are a working copy of those, kept to prepare and test changes. This
# says whether the two are the same:
#   scripts/check-svn-drift.sh [revision]        (default HEAD; needs svn)
# src/ against main/trunk/extensions/sockets, tests/ (its groups, peer.cls,
# certs/) against test/trunk/ooRexx/extensions/sockets, the chapter and its
# diagrams against docs/trunk/rexxextensions; and the files of ooRexx's old
# RxSock classes kept in rxsock/ against theirs. Exit status 1 and the
# differences if they are not ("<" ooRexx's SVN, ">" this repository).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
rev="${1:-HEAD}"
base="https://svn.code.sf.net/p/oorexx/code-0"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
get() {   # get <path in the repository> <name>
  for i in 1 2 3; do
    svn export -q --force -r "$rev" "$base/$1" "$tmp/$2" && return 0
    echo "svn export of $1 failed ($i), retrying" >&2; sleep 10
  done
  echo "cannot read $1 from SourceForge's SVN" >&2; exit 2
}
get main/trunk/extensions/sockets main
get test/trunk/ooRexx/extensions/sockets test
get docs/trunk/rexxextensions/en-US/socketscls.xml socketscls.xml
get docs/trunk/rexxextensions/en-US/images/sockets.ebnf sockets.ebnf
get docs/trunk/rexxextensions/en-US/images/sockets diagrams
doc="$root/doc/rexxextensions/en-US"
rc=0
cmp_dir() {  # cmp_dir <what> <theirs> <ours> [diff options]
  local what="$1" theirs="$2" ours="$3"; shift 3
  if diff -r --strip-trailing-cr "$@" "$theirs" "$ours" > "$tmp/diff.txt"; then
    echo "same: $what"
  else
    echo "DIFFERENT: $what"; head -60 "$tmp/diff.txt"; rc=1
  fi
}
cmp_dir "src/ and main/trunk/extensions/sockets" "$tmp/main" "$root/src"
# run.rex is this repository's own runner; framework/ is fetched, not ours
cmp_dir "tests/ and test/trunk/ooRexx/extensions/sockets" "$tmp/test" "$root/tests" -x run.rex -x framework
cmp_dir "the chapter (socketscls.xml)" "$tmp/socketscls.xml" "$doc/socketscls.xml"
cmp_dir "the diagrams' grammar (sockets.ebnf)" "$tmp/sockets.ebnf" "$doc/images/sockets.ebnf"
cmp_dir "the diagrams (images/sockets)" "$tmp/diagrams" "$doc/images/sockets"
# rxsock/: the files of ooRexx's RxSock classes kept here (rxsock/README.md),
# each against its own in SVN; what SVN has besides is not looked at.
get main/trunk/extensions/rxsock rxsock-main
get test/trunk/ooRexx/extensions/rxsock rxsock-test
get docs/trunk/rxsock/en-US rxsock-docs
cmp_files() {  # cmp_files <what> <theirs> <ours>
  local what="$1" theirs="$2" ours="$3" f bad=0
  : > "$tmp/diff.txt"
  while IFS= read -r f; do
    diff --strip-trailing-cr "$theirs/$f" "$ours/$f" >> "$tmp/diff.txt" 2>&1 || { echo "  differs: $f" >> "$tmp/diff.txt"; bad=1; }
  done < <(cd "$ours" && find . -type f | sed 's|^\./||' | sort)
  if [ $bad -eq 0 ]; then
    echo "same: $what"
  else
    echo "DIFFERENT: $what"; head -60 "$tmp/diff.txt"; rc=1
  fi
}
cmp_files "rxsock/main and main/trunk/extensions/rxsock (our files)" "$tmp/rxsock-main" "$root/rxsock/main"
cmp_files "rxsock/test and test/trunk/ooRexx/extensions/rxsock (our files)" "$tmp/rxsock-test" "$root/rxsock/test"
cmp_files "rxsock/docs and docs/trunk/rxsock (our files)" "$tmp/rxsock-docs" "$root/rxsock/docs/en-US"
if [ $rc -eq 0 ]; then
  echo "This repository and ooRexx's SVN ($(svn info --show-item revision "$base" 2>/dev/null || echo "$rev")) have the same ooSockets and RxSock files."
else
  echo "This repository and ooRexx's SVN differ: either a change here is still to be committed to SVN, or someone changed ooRexx's copy and it is to be brought here." >&2
fi
exit $rc
