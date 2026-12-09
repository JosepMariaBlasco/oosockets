#!/usr/bin/env rexx
/* Runs every *.testGroup in this directory (or those named as arguments) with ooRexxUnit and exits 1 if
   any test fails or errs. Needs: tests/framework (scripts/get-oorexxunit.sh),
   and the built library and oosockets.cls on REXX_PATH and on the library
   path (scripts/test.sh sets both). */

  parse source . . me
  dir = filespec("location", me)
  .local~bRunTestsLocally = .true          -- each group runs and prints itself
  .local~oosockets.tests.strict = .true    -- TLS and DTLS are tested, OpenSSL 3 or not (peer.cls)

  -- run.rex [group ...]: only those (by name, without .testGroup)
  parse arg only
  groups = .array~new
  call sysFileTree dir"*.testGroup", "found.", "FO"
  do i = 1 to found.0
    name = filespec("name", found.i)
    name = name~left(name~length - ".testGroup"~length)
    if only == "" | wordpos(name, only) > 0 then groups~append(found.i)
  end
  groups~sort

  -- OOSOCKETS_TEST_TIMES=n: each test that takes n seconds or more is said,
  -- with how long it took (to find what makes the suite slow somewhere).
  slow = value("OOSOCKETS_TEST_TIMES", , "ENVIRONMENT")
  if slow \== "" then do
    .local~oosockets.tests.slow = slow
    -- (on ooTest's result class: its superclass's methods, forwarded to)
    .ooTestCollectingParameter~define("startTest", "use arg t; if \t~isA(.TestSuite) then .local~oosockets.tests.t0 = .DateTime~new;" -
      "forward class (super)")
    .ooTestCollectingParameter~define("endTest", "use arg t; if \t~isA(.TestSuite), .local~hasEntry('OOSOCKETS.TESTS.T0') then do;" -
      "d = (.DateTime~new - .local['OOSOCKETS.TESTS.T0'])~totalSeconds;" -
      "if d >= .local['OOSOCKETS.TESTS.SLOW'] then say '  (time)' d~format(3, 1)'s' t~getName; end;" -
      "forward class (super)")
  end

  failed = 0; errors = 0; tests = 0
  do g over groups
    say
    say "=====" filespec("name", g)
    call (g)
    r = result
    tests += r~runCount; failed += r~failureCount; errors += r~errorCount
  end

  say
  say "===== Total:" groups~items "groups," tests "tests," failed "failures," errors "errors"
  if failed + errors > 0 then exit 1
  exit 0

::requires "ooTest.frm"
