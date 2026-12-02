#!/usr/bin/env rexx
/* Runs the test groups of rxsock/test against the classes in rxsock/main
   (copied next to them into a scratch directory, where their ::requires
   find them before ooRexx's installed ones); exit code 1 if a test fails
   or errs. Needs tests/framework (scripts/get-oorexxunit.sh) on REXX_PATH.
   Not part of ooRexx: this repository's way to run them.                  */
  parse source . . me
  here = filespec("location", me)
  sep = .File~separator
  scratch = .File~temporaryPath || sep || "rxsock-" || .DateTime~new~ticks
  call sysMkDir scratch
  do dir over .array~of("main", "test")
    call sysFileTree here || dir || sep || "*", "found.", "FO"
    do i = 1 to found.0
      call sysFileCopy found.i, scratch || sep || filespec("name", found.i)
    end
  end
  .local~bRunTestsLocally = .true
  failed = 0; errors = 0; tests = 0
  call sysFileTree scratch || sep || "*.testGroup", "found.", "FO"
  do i = 1 to found.0
    say
    say "=====" filespec("name", found.i)
    call (found.i)
    r = result
    tests += r~runCount; failed += r~failureCount; errors += r~errorCount
  end
  say
  say "===== Total:" found.0 "groups," tests "tests," failed "failures," errors "errors"
  if failed + errors > 0 then exit 1
  exit 0
