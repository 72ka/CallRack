#!/bin/sh
# Builds vendor/callrack-helper-<ver>.noarch.rpm (no compiler needed; it's shell + units).
set -eu
ver=${1:-1.0}
here=$(cd "$(dirname "$0")" && pwd)
out="$here/../vendor"
mkdir -p "$out"
rpmbuild -bb --define "ver $ver" --define "src $here" \
    --define "_rpmdir $out" --define "_rpmfilename callrack-helper-$ver.noarch.rpm" \
    "$here/callrack-helper.spec"
echo "built: $out/callrack-helper-$ver.noarch.rpm"
