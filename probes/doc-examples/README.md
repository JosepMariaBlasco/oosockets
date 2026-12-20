# The chapter's examples, run

`run.sh <build directory>` takes every Rexx example out of
`doc/rexxextensions/en-US/socketscls.xml` and runs it. An example that is a
whole program runs as printed; a fragment gets the lines before it that it
assumes (a connected socket, a server). What the examples name is on this
machine: `www.example.org` and the others are `127.0.0.1` with a certificate
of a test authority, its revocation lists and OCSP responder; the mail server,
the name server and the other end of each pair too. `runall.py` has what each
example is given (the table `X`), and changes only ports, addresses, file
names and the pinned fingerprint.

It prints what each example printed, to be read against its comments, and
`bad: 0` when all ended without an error. 20 December 2026, Linux, ooRexx
r14174, OpenSSL 3.0.13: 96 examples, `bad: 0`.

Not run: the two commands that make certificates are run by `run.sh` itself,
and the public Internet is not reached.
