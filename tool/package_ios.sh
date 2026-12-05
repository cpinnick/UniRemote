#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
test "$(uname -s)" = Darwin
flutter build ios --release --no-codesign --no-pub
stage="$(mktemp -d)"
trap 'rm -rf -- "$stage"' EXIT
mkdir -p "$stage/Payload" build/iphone
ditto build/ios/iphoneos/Runner.app "$stage/Payload/Runner.app"
destination="$PWD/build/iphone/UniRemote.ipa"
(cd "$stage" && /usr/bin/zip -q -r -y "$stage/UniRemote.ipa" Payload)
python3 tool/verify_ipa.py "$stage/UniRemote.ipa"
mv "$stage/UniRemote.ipa" "$destination"
(cd build/iphone && shasum -a 256 UniRemote.ipa > SHA256SUMS.txt)
