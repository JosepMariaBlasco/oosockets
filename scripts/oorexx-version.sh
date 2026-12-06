# The ooRexx ooSockets builds and tests against. The CI and the session
# setup both read this file, so the two never differ. It is trunk (the user,
# 4/12/2026: ooSockets on trunk, in place of the family's r13704). The
# minimum is main/trunk r13807, which has ooSockets' messages (bug #2203).
# The family's revision is r13815 (the coordinator, 5/12/2026); SourceForge
# has no builds of it, and r13822 is the first after it that has them on
# every platform (r13819, r13820: ooSockets' Jenkins fixes; r13821, r13822:
# CMake). From SourceForge's builds; from SVN only when SourceForge has none
# (scripts/get-oorexx.sh).
OOREXX_REV=13822        # main/trunk r13822
OOREXX_TEST_REV=13820   # ooRexx's test suite (ooRexxUnit), test/trunk r13820
