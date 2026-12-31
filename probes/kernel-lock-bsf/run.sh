#!/usr/bin/env bash
# run.sh: BSF4ooRexx850 with ooRexx without ($WITHOUT) and with ($WITH) the patch of bug #2207
here="$(cd "$(dirname "$0")" && pwd)"; cd "$here"; T="$RUNNER_TEMP/bsf"; mkdir -p "$T"
case "$(uname -s)" in
  Darwin) sys=mac; S=: ;;
  Linux)  sys=linux; S=: ;;
  *)      sys=win; S=';'; T="$(cygpath -m "$T")" ;;
esac
# the newest release of BSF4ooRexx850 on SourceForge
u="$(curl -fsSL --retry 3 'https://sourceforge.net/projects/bsf4oorexx/rss?path=/GA' | grep -o 'https://[^<"]*BSF4ooRexx_install_v850-[0-9]*[^<"]*\.zip/download' | head -1)"
echo "BSF4ooRexx850: $(basename "$(dirname "$u")")"
for i in 1 2 3; do curl -fsSL --retry 3 -o "$T/bsf.zip" "$u" && break; sleep 5; done
(cd "$T" && if [ $sys = win ]; then 7z x -y bsf.zip > /dev/null; else unzip -q -o bsf.zip; fi)
B="$T/bsf4oorexx"; L="$B/install/lib"; ls "$L"
[ $sys = win ] && export JAVA_HOME="$(cygpath -m "$JAVA_HOME")"
[ $sys = win ] && here="$(cygpath -m "$here")"   # Java wants D:/..., not /d/...
export CLASSPATH="$(ls "$B"/lib/bsf4ooRexx-v850-*-bin.jar | head -1)$S$here" REXX_PATH="$B"
javac CallLoop.java CallTimes.java Nested.java
P0="$PATH"
if command -v timeout > /dev/null; then lim() { timeout -k 3 "$@"; }; else
  # (macOS takes DYLD_LIBRARY_PATH away from its own programs, such as perl)
  lim() { local n=$1; shift; perl -e 'alarm shift; $ENV{DYLD_LIBRARY_PATH} = shift; exec @ARGV' "$n" "$DYLD_LIBRARY_PATH" "$@"; }
fi
use() { # without|with
  local h="$WITHOUT"; [ "$1" = with ] && h="$WITH"
  case $sys in
    mac)   cp "$L"/libBSF4ooRexx850.dylib* "$h/lib/" 2>/dev/null; [ -f "$h/lib/libBSF4ooRexx850.dylib" ] || cp "$L/libBSF4ooRexx850.dylib-universal" "$h/lib/libBSF4ooRexx850.dylib"
           export DYLD_LIBRARY_PATH="$h/lib:$JAVA_HOME/lib/server" PATH="$h/bin:$P0" ;;
    linux) cp "$L/libBSF4ooRexx850.so-64-$([ "$(uname -m)" = aarch64 ] && echo arm64 || echo amd64)" "$h/lib/libBSF4ooRexx850.so"
           export LD_LIBRARY_PATH="$h/lib:$JAVA_HOME/lib/server" PATH="$h/bin:$P0" ;;
    win)   cp "$L/BSF4ooRexx850.dll-64-amd64" "$h/bin/BSF4ooRexx850.dll"; export PATH="$(cygpath -u "$h/bin"):$P0:$(cygpath -u "$JAVA_HOME")/bin/server" ;;
  esac
}
one() { # seconds program arguments...
  # (into a file: on Windows rxapi, which the first rexx starts, would keep a pipe open)
  local s=$1 t=$SECONDS o e; shift; lim "$s" $X rexx "$@" > "$RUNNER_TEMP/one.txt" 2>&1 < /dev/null; e=$?; o="$(cat "$RUNNER_TEMP/one.txt")"
  echo "$(printf '%-8s' $k) $* | $(echo "$o" | tr -d '\r' | grep -E ' calls| pictures| good' | cut -c1-330)$( [ $e = 0 ] || echo " [exit $e after $((SECONDS - t)) s: $(echo "$o" | tr -d '\r' | grep -v '^$' | tail -2 | tr '\n' ' ' | cut -c1-300)]")"
}
for k in without with; do use $k; rexx -v > "$RUNNER_TEMP/one.txt" 2>&1 < /dev/null; echo "$k: $(head -1 "$RUNNER_TEMP/one.txt" | tr -d '\r')"; done
nproc 2>/dev/null || sysctl -n hw.ncpu
X=
: "${ROUNDS:=1 2}"
echo "=== the simplest programs first"
cat > v.rex <<'EOR'
parse version v; say v; say .bsf4rexx~version bsf.import("java.lang.System")~getProperty("java.version") "calls"
::requires "BSF.CLS"
EOR
for k in without with; do use $k; one 40 v.rex; type -p rexx timeout; done
echo "=== Java threads call without a pause: javathreads.rex threads spinners seconds"
for a in "1 4" "8 4" "8 0" "4 16" "32 16"; do for r in $ROUNDS; do for k in without with; do use $k; one 40 javathreads.rex $a 2; done; done; done
echo "=== Java threads call every 20 ms: calltimes.rex threads spinners seconds pause"
for a in "1 1" "1 4" "1 16"; do for r in $ROUNDS; do for k in without with; do use $k; one 40 calltimes.rex $a 3 20; done; done; done
echo "=== Rexx calls Java: rexx2java.rex spinners calls"
for a in 0 1 4 16; do for r in $ROUNDS; do for k in without with; do use $k; one 40 rexx2java.rex $a 1000; done; done; done
echo "=== short-lived Java threads, nested calls: nested.rex threads rounds depth spinners"
for a in "16 40 5 0" "16 20 5 4"; do for r in $ROUNDS; do for k in without with; do use $k; one 40 nested.rex $a; done; done; done
echo "=== a JavaFX window: fxtimes.rex spinners seconds"
[ $sys = linux ] && X="xvfb-run -a"
for a in 0 1 4 16; do for r in $ROUNDS; do for k in without with; do use $k; one 40 fxtimes.rex $a 4; done; done; [ $sys = mac ] && [ $a = 0 ] && break; done
exit 0
