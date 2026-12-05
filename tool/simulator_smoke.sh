#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
device="$(xcrun simctl list devices available -j | python3 -c 'import sys,json; d=json.load(sys.stdin)["devices"]; print(next(v["udid"] for k in sorted(d,reverse=True) if "iOS" in k for v in d[k] if v["name"].startswith("iPhone")))')"
xcrun simctl boot "$device" || xcrun simctl bootstatus "$device" -b
flutter build ios --simulator --debug --no-pub
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" build/ios/iphonesimulator/Runner.app
# Flutter debug simulations need a debugger on physical devices only.
record="$(xcrun simctl launch "$device" app.uniremote.controller)"
pid="${record##*: }"
sleep 6
kill -0 "$pid"
xcrun simctl io "$device" screenshot build/iphone/simulator.png
test -s build/iphone/simulator.png
xcrun simctl terminate "$device" app.uniremote.controller
xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -configuration Debug -destination "id=$device" -parallel-testing-enabled NO -only-testing:RunnerTests test
