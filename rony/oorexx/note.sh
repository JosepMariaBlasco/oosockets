#!/usr/bin/env bash
# note.sh title file [lines]: a file as an annotation of the run
t="$(tr -d '\r' < "$2" | tail -n "${3:-200}" | cut -c1-260 | sed -e 's/%/%25/g' | awk '{printf "%s%%0A", $0}')"; echo "::notice title=$1::$t"
