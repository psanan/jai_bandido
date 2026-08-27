#!/usr/bin/env sh
set -e

cd "$(dirname "$0")/.."

if [ $# -gt 0 ]; then
    ./jai/bin/jai-macos tests/regression.jai - "$@"
else
    ./jai/bin/jai-macos tests/regression.jai
fi

