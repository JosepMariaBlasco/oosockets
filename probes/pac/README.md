# Can we run a proxy script (PAC) ourselves on every Unix system?

Probe of 22/12/2026, for v87's design; not part of ooSockets. `helper.c` runs
one script with a small JavaScript engine (QuickJS, or its fork QuickJS-ng),
in a process of its own that has only its standard input and output, and is
confined where the system can (seccomp, Capsicum, pledge). `parent.c` starts
it, answers its lookups and kills it at the timeout. `engines.sh` fetches the
engines (nothing of theirs is kept here), `run.sh` builds and runs all.
