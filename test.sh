#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
dir="$(mktemp -d "${TMPDIR:-/tmp}/CloudPauseTests.XXXXXX")"
trap 'rm -rf "$dir"' EXIT
xcrun swiftc -swift-version 5 -target arm64-apple-macosx14.0 -module-cache-path "${TMPDIR:-/tmp}/CloudPauseModules" -DTESTING App/{Services,Engine,Recovery}.swift Tests/*.swift -o "$dir/Test"
"$dir/Test"
