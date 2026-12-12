# Hostinfo threads probe (bug #2222)

`test_hostinfo_threads` (RxSock, test r13971) failed on macOS ARM with the
fix of main r13970: 2 of 24,000 answers differed in *RxSock classes*, 1 in
*In ooRexx's tree* (`main` e3d7801, 12/12/2026). It passes on Linux and
Windows. The test does not say what differed; `probe.rex` does, for the same
three lookups, first in one thread and then in 8.

Suspect: `hostEntToStem` (rxsock.cpp) turns the addresses into text with
`inet_ntoa()` after the lock is released. glibc and Windows keep its buffer
per thread; macOS's libc has one static buffer, which it first fills with
`"[inet_ntoa error]"`.

Here, Ubuntu 24.04: r13968 (before the fix) 56 of 2,400 differed, names
mixed up and one `7.0.0.1`; r13978, none in one thread or in 8.

Workflow: `.github/workflows/hostinfo-threads-probe.yml` (macOS ARM and
Intel, Ubuntu as a control; five runs of 8 threads, one of 16).
