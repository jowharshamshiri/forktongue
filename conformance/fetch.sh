#!/bin/bash
# Copyright 2026 The forktongue contributors
# SPDX-License-Identifier: Apache-2.0

# Puts Unicode's files for UTS #46, version 18.0.0, in FOLDER, each checked against its SHA-256:
#
#   conformance/fetch.sh FOLDER

set -euo pipefail
[ $# = 1 ] || { echo "usage: $0 FOLDER" >&2; exit 2; }
mkdir -p "$1"
cd "$1"

# fetch SHA256 FILE: a file that is there already is checked and kept.
fetch() {
  if [ ! -f "$2" ]; then
    curl --fail --silent --show-error --location --output "$2.part" "https://www.unicode.org/Public/18.0.0/idna/$2"
    echo "$1  $2.part" | sha256sum --check --quiet
    mv "$2.part" "$2"
  fi
  echo "$1  $2" | sha256sum --check --quiet
}

fetch a03b1eb38032268c696406a83f0972d6a815acd2c8d4151d42ec0fda70ffced1 IdnaMappingTable.txt
fetch 0236b75c5b20dfd857b3b5cf75509887959d6ab00d6c7bda9b7dc3df518c1fde IdnaTestV2.txt
