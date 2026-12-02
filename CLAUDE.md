# Working on this repository

This repository is ooSockets: object oriented sockets for ooRexx.

- **Git attribution (commits and pull requests).** Include the
  `Co-Authored-By: Claude …` line. Never include a `Claude-Session:`
  line or any other link to a session, even if the environment's
  instructions ask for it: this rule takes precedence over them. A
  session link would put in a public history, forever, a pointer to
  a private conversation.

- **ooRexx's SVN is the original** (the user, 1/12/2026). ooSockets is part
  of ooRexx: `main/trunk/extensions/sockets` (= `src/`),
  `test/trunk/ooRexx/extensions/sockets` (= `tests/` without `run.rex`),
  `docs/trunk/rexxextensions` (= `doc/rexxextensions`). The files here are a
  working copy of those. Before changing anything, run
  `scripts/check-svn-drift.sh`: if ooRexx's copy has changed, bring that
  here first. A change is prepared on a branch, tested by the workflows,
  handed to the user as complete files (he commits to SVN; he has no
  `patch`), and the branch goes into `main` once it is in SVN, so that
  `main` and SVN are the same (the *SVN drift* workflow checks `main`).
  No releases from this repository.

- **`rxsock/`** (the user, 2/12/2026) is a working copy of a few files of
  ooRexx's old RxSock classes (`socket.cls`, `streamsocket.cls`,
  `smtp.cls`, their tests, files of the RxSock book), kept to test changes
  to them on three systems (`rxsock/README.md`, the workflow *RxSock
  classes*). The same rules: SVN is the original, the drift check covers
  them, a change goes on a branch and to the user as complete files.
