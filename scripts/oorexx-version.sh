# The ooRexx ooSockets builds and tests against. The CI and the session
# setup both read this file, so the two never differ. It is trunk (the user,
# 4/12/2026: ooSockets on trunk, in place of the family's r13704), also the
# minimum: main/trunk r13807 has ooSockets' messages (bug #2203). From
# SourceForge's builds; from SVN only when SourceForge has none
# (scripts/get-oorexx.sh).
OOREXX_REV=13807        # main/trunk r13807
OOREXX_TEST_REV=13810   # ooRexx's test suite (ooRexxUnit), test/trunk
