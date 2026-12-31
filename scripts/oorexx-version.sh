# The ooRexx ooSockets builds and tests against: main/trunk at its newest
# revision, from SVN, and ooRexx's test suite (ooRexxUnit) from the newest
# test/trunk; nothing pinned (the family's rule, the user, 7/12/2026, while
# ooRexx 5.3.0 is in alpha: SourceForge keeps only its five newest builds,
# so a pinned build is soon gone). The CI and the session setup both read
# this file. OOREXX_REV and OOREXX_TEST_REV, if set, choose other revisions
# (a run started by hand, a bisection); a workflow asks once, in its job
# "revisions", and gives every job the same two.
#
# The minimum (README, "Building"): the newest trunk revision ooSockets has
# been verified on, raised whenever the install or the docs are touched.
# (r14501: pac.cls raises ooRexx's 48.7; r14471: a HALT is not lost any more.)
OOREXX_MIN_REV=14501

# The newest revision of a tree of ooRexx's SVN: SourceForge's server gives it
# in the ETag of the tree's directory (W/"13857//main/trunk"), so no svn
# client is needed; "svn info" if the server does not.
oorexx_newest() {
  local url="https://svn.code.sf.net/p/oorexx/code-0/$1/" r=""
  r="$(curl -fsSI --retry 3 "$url" 2>/dev/null | tr -d '\r' \
       | sed -n 's|^[Ee][Tt][Aa][Gg]: *W/"\([0-9][0-9]*\)//.*|\1|p' | head -1)" || true
  if [ -z "$r" ] && command -v svn > /dev/null; then
    r="$(svn info --show-item last-changed-revision "$url" 2>/dev/null)" || true
  fi
  [ -n "$r" ] || { echo "cannot ask SourceForge's SVN for the newest revision of $1" >&2; return 1; }
  echo "$r"
}

: "${OOREXX_REV:=$(oorexx_newest main/trunk)}"
: "${OOREXX_TEST_REV:=$(oorexx_newest test/trunk)}"
[ -n "$OOREXX_REV" ] && [ -n "$OOREXX_TEST_REV" ] || { echo "no ooRexx revision" >&2; exit 1; }
export OOREXX_REV OOREXX_TEST_REV
