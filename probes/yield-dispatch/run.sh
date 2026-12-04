#!/usr/bin/env bash
# Runs the dispatch probes with the ooRexx whose home is $1, one line of
# results each, into summary-<label>.txt:
#   probes/yield-dispatch/run.sh <label> <ooRexx home>
# Never fails: a probe that does not end (a lost wake-up) is killed after
# its timeout and recorded with its exit status (124).
here="$(cd "$(dirname "$0")" && pwd)"
label="$1"; home="$2"
out="yield-$label.log"; : > "$out"
export PATH="$home/bin:$PATH" LD_LIBRARY_PATH="$home/lib" DYLD_LIBRARY_PATH="$home/lib"
rexx -v 2>&1 | head -1 | tee -a "$out"
to() { if command -v timeout > /dev/null; then timeout "$@"; else shift; "$@"; fi; }

# the API host: built against this ooRexx
api="$PWD/apicallers-$label"
case "$(uname -s)" in
  Linux)  g++ -std=c++11 -O2 -I"$home/include" "$here/apicallers.cpp" -o "$api" \
            -L"$home/lib" -lrexx -lrexxapi -lpthread -Wl,-rpath,"$home/lib" >> "$out" 2>&1 ;;
  Darwin) clang++ -std=c++11 -O2 -I"$home/include" "$here/apicallers.cpp" -o "$api" \
            -L"$home/lib" -lrexx -lrexxapi -Wl,-rpath,"$home/lib" >> "$out" 2>&1 ;;
  *)      MSYS2_ARG_CONV_EXCL='*' cl -nologo -EHsc -O2 -I"$(cygpath -w "$home/include")" \
            "$(cygpath -w "$here/apicallers.cpp")" -Fe"$(cygpath -w "$api.exe")" \
            -link -LIBPATH:"$(cygpath -w "$home/lib")" rexx.lib rexxapi.lib >> "$out" 2>&1
          api="$api.exe" ;;
esac

one() {  # one <name> <command...>
  local name="$1"; shift
  echo "---- $name" >> "$out"
  to 120 "$@" > one.log 2>&1; local rc=$?
  cat one.log >> "$out"
  printf '%-12s exit %3s  %s\n' "$name" "$rc" "$(tail -1 one.log)" | tee -a "summary-$label.txt"
}
f() { if command -v cygpath > /dev/null; then cygpath -w "$1"; else echo "$1"; fi; }
for i in 1 2; do one yield50 rexx "$(f "$here/yield50.rex")"; done
for n in 2 4 16 64; do one "spin $n" rexx "$(f "$here/many.rex")" "$n" 2 spin; done
for i in 1 2; do one "guard 16" rexx "$(f "$here/many.rex")" 16 2 guard; done
one "native 16" rexx "$(f "$here/many.rex")" 16 2 native
if [ -x "$api" ]; then
  for i in 1 2; do one "api 8/4" "$api" 8 4 2; done
  one "api 8/0" "$api" 8 0 2
  one "api 32/16" "$api" 32 16 2
else
  echo "api: not built (see $out)" | tee -a "summary-$label.txt"
fi
exit 0
