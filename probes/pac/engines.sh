#!/bin/sh
# The engines' sources, at the revisions measured, into probes/pac/engines
set -e
cd "$(dirname "$0")"; mkdir -p engines
curl -fsSL https://github.com/bellard/quickjs/archive/6daaa0f12ac4614ffe81376f6f86cc962d4693e7.tar.gz | tar xz -C engines && mv engines/quickjs-6daaa0f12ac4614ffe81376f6f86cc962d4693e7 engines/quickjs
curl -fsSL https://github.com/quickjs-ng/quickjs/archive/664effea99bd2d0dcb22e7359e10c724dedf10f3.tar.gz | tar xz -C engines && mv engines/quickjs-664effea99bd2d0dcb22e7359e10c724dedf10f3 engines/quickjs-ng
