#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="$PWD/build/iphone"
bundle=app.uniremote.controller
device="$(xcrun simctl list devices available -j | python3 -c 'import sys,json; d=json.load(sys.stdin)["devices"]; print(next(v["udid"] for k in sorted(d,reverse=True) if "iOS" in k for v in d[k] if v["name"].startswith("iPhone")))')"
xcrun simctl boot "$device" || xcrun simctl bootstatus "$device" -b
wait_file() {
  local path="$1"
  for ((i=0;i<600;i++)); do
    if [[ -s "$path" ]]; then return 0; fi
    if [[ -n "${gallery_dir:-}" && -s "$gallery_dir/kk-gallery-error" ]]; then
      cat "$gallery_dir/kk-gallery-error" >&2
      return 1
    fi
    sleep .15
  done
  echo "Timed out at $(basename "$path")" >&2
  if [[ -f "$RUNNER_TEMP/kk-gallery-console.log" ]]; then tail -40 "$RUNNER_TEMP/kk-gallery-console.log" >&2; fi
  return 1
}

baseline=a6fff04c0b15e50dc5cce48b2aac33f480938699
previous="$RUNNER_TEMP/kk-baseline"
git fetch --quiet --depth=1 origin "$baseline"
git worktree add --quiet --detach "$previous" "$baseline"
cp tool/upgrade_seed.dart "$previous/tool/"
(
  cd "$previous"
  flutter --suppress-analytics pub get --enforce-lockfile
  flutter build ios --simulator --debug --no-pub --target tool/upgrade_seed.dart
)
xcrun simctl bootstatus "$device" -b
xcrun simctl status_bar "$device" override --time '9:41' --batteryState charged --batteryLevel 100
xcrun simctl install "$device" "$previous/build/ios/iphonesimulator/Runner.app"
xcrun simctl launch "$device" "$bundle"
old_data="$(xcrun simctl get_app_container "$device" "$bundle" data)"
wait_file "$old_data/tmp/kk-seeded"
xcrun simctl terminate "$device" "$bundle"

flutter build ios --simulator --debug --no-pub --target tool/simulator_gallery.dart
xcrun simctl install "$device" build/ios/iphonesimulator/Runner.app
xcrun simctl launch --console "$device" "$bundle" > "$RUNNER_TEMP/kk-gallery-console.log" 2>&1 &
gallery_dir="$(xcrun simctl get_app_container "$device" "$bundle" data)/tmp"
wait_file "$gallery_dir/kk-gallery-started"
wait_file "$gallery_dir/kk-gallery-migrated"
echo 'Verified 1.0.1 preferences, profile and native Keychain credential after over-install.'
for shot in onboarding remote discovery vizio-pairing apps; do
  wait_file "$gallery_dir/kk-gallery-$shot"
  xcrun simctl io "$device" screenshot "$out/$shot.png"
  echo captured > "$gallery_dir/kk-gallery-$shot-ok"
done

wait_file "$gallery_dir/kk-gallery-audio-center"
xcrun simctl io "$device" screenshot "$out/audio-center.png"
echo ready > "$gallery_dir/kk-gallery-audio-center-ok"
wait_file "$gallery_dir/kk-gallery-audio-record"
xcrun simctl io "$device" recordVideo --codec=h264 "$RUNNER_TEMP/kk-audio.mov" >"$RUNNER_TEMP/kk-audio-recorder.log" 2>&1 &
audio_recorder=$!
for ((i=0;i<70;i++)); do
  if grep -iq 'recording started' "$RUNNER_TEMP/kk-audio-recorder.log"; then break; fi
  sleep .05
done
kill -0 "$audio_recorder"
echo ready > "$gallery_dir/kk-gallery-audio-record-ok"
wait_file "$gallery_dir/kk-gallery-home-theater"
xcrun simctl io "$device" screenshot "$out/home-theater.png"
echo ready > "$gallery_dir/kk-gallery-home-theater-ok"
wait_file "$gallery_dir/kk-gallery-audio-end"
kill -INT "$audio_recorder"
wait "$audio_recorder" || test -s "$RUNNER_TEMP/kk-audio.mov"
echo ready > "$gallery_dir/kk-gallery-audio-end-ok"

wait_file "$gallery_dir/kk-gallery-record"
xcrun simctl io "$device" recordVideo --codec=h264 "$RUNNER_TEMP/kk-startup.mov" >"$RUNNER_TEMP/kk-recorder.log" 2>&1 &
recorder=$!
for ((i=0;i<70;i++)); do
  if grep -iq 'recording started' "$RUNNER_TEMP/kk-recorder.log"; then break; fi
  sleep .05
done
kill -0 "$recorder"
echo ready > "$gallery_dir/kk-gallery-record-ok"
wait_file "$gallery_dir/kk-gallery-hero"
xcrun simctl io "$device" screenshot "$out/startup.png"
wait_file "$gallery_dir/kk-gallery-end"
kill -INT "$recorder"
wait "$recorder" || test -s "$RUNNER_TEMP/kk-startup.mov"
echo ready > "$gallery_dir/kk-gallery-end-ok"
wait_file "$gallery_dir/kk-gallery-complete"
if ! command -v ffmpeg >/dev/null; then HOMEBREW_NO_AUTO_UPDATE=1 brew install ffmpeg; fi
# Keep the entire actual replay including its transition. Drop any lead-in from
# setting up the recorder on the settings page.
ffmpeg -nostdin -hide_banner -loglevel error -y -i "$RUNNER_TEMP/kk-audio.mov" -map 0:v:0 -an -map_metadata -1 -vf 'scale=600:-2:flags=lanczos,fps=30' -c:v libx264 -crf 19 -pix_fmt yuv420p -movflags +faststart "$out/audio-demo.mp4"
ffmpeg -nostdin -hide_banner -loglevel error -xerror -i "$out/audio-demo.mp4" -f null -
duration="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$RUNNER_TEMP/kk-startup.mov")"
start="$(python3 -c 'import sys;print(max(0,float(sys.argv[1])-3.65))' "$duration")"
ffmpeg -nostdin -hide_banner -loglevel error -y -ss "$start" -i "$RUNNER_TEMP/kk-startup.mov" -map 0:v:0 -an -map_metadata -1 -vf 'scale=600:-2:flags=lanczos,fps=30' -c:v libx264 -crf 19 -preset fast -pix_fmt yuv420p -movflags +faststart "$out/startup.mp4"
ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,width,height,duration -of json "$out/startup.mp4"
ffmpeg -nostdin -hide_banner -loglevel error -xerror -i "$out/startup.mp4" -f null -
ffprobe -v error -show_entries stream=codec_name,width,height,duration,avg_frame_rate -of json "$out/audio-demo.mp4"
python3 - "$out" <<'PY'
from pathlib import Path
import sys, hashlib, struct
images=list(Path(sys.argv[1]).glob('*.png'))
assert len(images)>=8 and len({hashlib.sha256(p.read_bytes()).digest() for p in images})==len(images)
for p in images:
    w,h=struct.unpack('>II',p.read_bytes()[16:24])
    assert w>=640 and h>w and p.stat().st_size>30000, p.name
print('Verified eight unique portrait simulator captures and a retained 1.0.1 preferences and Keychain installation.')
PY
xcrun simctl terminate "$device" "$bundle"
flutter build ios --simulator --debug --config-only --no-pub --target lib/main.dart
xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -configuration Debug -destination "id=$device" -parallel-testing-enabled NO -only-testing:RunnerTests test
