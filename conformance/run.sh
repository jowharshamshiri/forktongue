#!/bin/bash
# Copyright 2026 The forktongue contributors
# SPDX-License-Identifier: Apache-2.0

# Checks that src/tables.rt is what table/ makes from Unicode's IdnaMappingTable.txt, that forktongue agrees with that file on
# every character, and that it passes IdnaTestV2.txt and the cases of web-platform-tests in wpt/.
#
#   conformance/run.sh           fails if one of these does not hold
#   conformance/run.sh --table   writes src/tables.rt anew
#
# DATA names a folder for Unicode's two files, which this script fetches, each checked against its SHA-256. By default they go in
# conformance/data, which git leaves alone.

set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
[ $# = 0 ] || [ "$*" = --table ] || { echo "usage: $0 [--table]" >&2; exit 2; }
data=${DATA:-$PWD/data}
./fetch.sh "$data"
sha256sum --check --strict --quiet SHA256SUMS
made=$(mktemp)
trap 'rm "$made"' EXIT
../tools/bazel.sh build //table
bazel-bin/table/table "$data/IdnaMappingTable.txt" "$made"
if [ "$*" = --table ]; then
  cat "$made" > ../src/tables.rt
  exit
fi
cmp "$made" ../src/tables.rt || { echo "error: src/tables.rt is not what table/ makes from Unicode's file" >&2; exit 1; }
../tools/bazel.sh build //:conformance
bazel-bin/conformance "$data" wpt
