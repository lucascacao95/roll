#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Requires a logged-in macOS desktop. Uses only generated, disposable files.
output=build/ImportInterfaceCheck
mkdir -p "$output"
sources=()
for source in PhotoImporter/*.swift; do
  [[ "$source" == PhotoImporter/PhotoImporterApp.swift ]] || sources+=("$source")
done
xcrun swiftc -swift-version 6 "${sources[@]}" scripts/tests/ImportInterface.swift -o "$output/check"
"$output/check"
