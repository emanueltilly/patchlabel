#!/bin/bash
# Runs the core checks. Optional argument: folder for a sample PDF and a picture of all looks.
source "$(dirname "$0")/common.sh"
build_core
link Checks "$BUILD/Checks"
"$BUILD/Checks" "$@"
