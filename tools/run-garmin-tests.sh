#!/usr/bin/env bash
# Build the (:test) functions and run them in the Connect IQ simulator, headless.
#
# Runs inside the garmin-connectiq-dev image (see ~/Github/Garmin-ubuntu), so it
# works from a plain terminal, without VS Code or a display:
#
#   tools/run-garmin-tests.sh [device]        # default device: fenix7
#
# Exit status is non-zero when the build fails or any test fails.
set -euo pipefail

DEVICE="${1:-fenix7}"
IMAGE="${GARMIN_DEV_IMAGE:-garmin-connectiq-dev:latest}"
DATA="${GARMIN_DEV_DATA:-$HOME/garmin-dev/ConnectIQ}"
PROJECT="$(cd "$(dirname "$0")/.." && pwd)"

if [ "${1:-}" != "--inside" ]; then
  exec docker run --rm \
    -v "$DATA:/home/garmin/.Garmin/ConnectIQ" \
    -v "$PROJECT:$PROJECT" -w "$PROJECT" \
    "$IMAGE" bash "$PROJECT/tools/run-garmin-tests.sh" --inside "$DEVICE"
fi

# --- inside the container ---------------------------------------------------
DEVICE="$2"
CIQ="$HOME/.Garmin/ConnectIQ"
PATH="$(cat "$CIQ/current-sdk.cfg")bin:$PATH"
OUT="$(mktemp -d)"

monkeyc -t -f "monkey.jungle;test.jungle" -d "$DEVICE" \
  -o "$OUT/test.prg" -y "$CIQ/Keys/developer_key" 2>&1 | grep -v '^WARNING' || true
[ -f "$OUT/test.prg" ] || { echo "build failed" >&2; exit 2; }

# The simulator needs an X display; Xvfb provides one without a screen.
Xvfb :99 -screen 0 1024x768x24 >/dev/null 2>&1 &
export DISPLAY=:99
simulator >/dev/null 2>&1 &

# monkeydo fails until the simulator is listening; retry for up to ~30 s.
for _ in $(seq 1 30); do
  if monkeydo "$OUT/test.prg" "$DEVICE" -t >"$OUT/result.txt" 2>&1; then break; fi
  if grep -q "PASSED\|FAILED\|ERROR" "$OUT/result.txt"; then break; fi
  sleep 1
done
cat "$OUT/result.txt"
grep -q "^PASSED" "$OUT/result.txt" && ! grep -q "^FAILED\|^ERROR" "$OUT/result.txt"
