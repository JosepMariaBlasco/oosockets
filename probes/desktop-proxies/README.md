# The desktops' proxy settings, for real (v87)

`run.sh` sets GNOME's proxy settings with `gsettings` (in a session bus of its
own, with a home directory of its own) and writes KDE's `kioslaverc`, and checks
what `src/sysproxy.h` reads. `desk.cpp` has no ooRexx in it, so that this runs on
every Unix system (the workflow *Desktop proxies*). With `rexx` and ooSockets to
be found, it asks `Network~proxyFor` too (`../system-proxy/ask.rex`).
