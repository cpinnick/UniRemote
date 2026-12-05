#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
test "$(uname -s)" = Darwin
flutter build ios --release --no-codesign --no-pub
stage="$(mktemp -d)"
trap 'rm -rf -- "$stage"' EXIT
mkdir -p "$stage/Payload" build/iphone
app="$stage/Payload/Runner.app"
ditto build/ios/iphoneos/Runner.app "$app"
# A Flutter AOT framework can arrive with mode 0644 after an unsigned build.
chmod 0755 "$app/Runner" "$app/Frameworks/App.framework/App" "$app/Frameworks/Flutter.framework/Flutter"
destination="$PWD/build/iphone/UniRemote.ipa"
(cd "$stage" && /usr/bin/zip -q -r -y "$stage/UniRemote.ipa" Payload)
python3 tool/verify_ipa.py "$stage/UniRemote.ipa"
mv "$stage/UniRemote.ipa" "$destination"
(cd build/iphone && shasum -a 256 UniRemote.ipa > SHA256SUMS.txt)
