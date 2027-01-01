#!/bin/bash
# ./build.sh        builds Odjezdy-PID-Ubuntu.deb in the folder above. Runs on a Mac or Linux; needs nFPM (brew install nfpm).
# ./build.sh test   runs the tests; add a path to stops.json for the stop list and live checks
# For a new version raise app/VERSION first.
set -euo pipefail
cd "$(dirname "$0")"
if [ "${1:-}" = test ]; then exec python3 app/test.py "${@:2}"; fi
export VERSION
VERSION=$(cat app/VERSION)
nfpm package -f linux/nfpm.yaml -p deb -t ../Odjezdy-PID-Ubuntu.deb
