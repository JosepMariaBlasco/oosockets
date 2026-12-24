# Confining oosockets-pac on macOS

Measurements only, never for `main`. `run.sh` builds `confine.cpp` and tries,
in a process of its own each, what a script that has taken the program over
could try, after each way of confining it (`profiles.h`): `none` (the control:
everything should be DONE), `pure` (`kSBXProfilePureComputation`, the documented
one), `deny` (`(deny default)`), `listed`, `killed` (and a list of system calls),
`traps` (and a list of Mach traps), `final` (and nothing about other processes). Then the engine itself (`src/pac.cpp`)
under each. `no N`: refused, with errno N; `sig N`: ended by a signal.
