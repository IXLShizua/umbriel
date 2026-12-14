#!/usr/bin/env bash
# harness: outputs=2
# Dragging a window from one monitor over a fullscreen window on another monitor keeps both the dragged window and the
# insert hint above fullscreen across leading, middle stack, and trailing scrolling zones.
set -euo pipefail
source "$UMBRIEL_HARNESS_LIB"

readonly BTN_LEFT=272
readonly LAYOUT_W=2560
readonly LAYOUT_H=720
readonly SHOT="$UMBRIEL_RUNTIME_DIR/fullscreen-cross-output-hint.png"

cat >> "$UMBRIEL_CONFIG" <<'EOF'

[colors]
insert_hint = "#FF0000FF"

[appearance]
drag_opacity = 0.0

[animation]
enabled = false

[output.HEADLESS-1]
position = [0, 0]

[output.HEADLESS-2]
position = [1280, 0]

[[window_rule]]
match.title = "^full$"
default_output = "HEADLESS-2"

[[window_rule]]
match.title = "^dragged$"
default_output = "HEADLESS-1"
EOF
"$UMBRIEL" msg config-reload > /dev/null

foot --title=full sh -c 'sleep 120' > /dev/null 2>&1 &
await_window full
"$UMBRIEL" msg window-toggle-fullscreen > /dev/null
"$UMBRIEL" settle
"$UMBRIEL" windows --json | jq -e 'any(.[]; .title == "full" and .fullscreen and .output == "HEADLESS-2")' > /dev/null

foot --title=dragged sh -c 'sleep 120' > /dev/null 2>&1 &
await_window dragged
"$UMBRIEL" settle
"$UMBRIEL" windows --json | jq -e 'any(.[]; .title == "dragged" and .output == "HEADLESS-1")' > /dev/null

read -r from_x from_y < <("$UMBRIEL" windows --json | jq -r '
  .[] | select(.title == "dragged") | "\(.x + .w / 2 | round) \(.y + .h / 2 | round)"
')

# Leading [32px..20%] (x=1360 -> local 80), middle stack (x=1920 -> local 640), and trailing [80%..W-32px] (x=2480 -> local 1200).
pointer_hold "$LAYOUT_W" "$LAYOUT_H" mod logo move "$from_x" "$from_y" press "$BTN_LEFT" \
  -- move 1360 360 mark leading hold move 1920 360 mark middle hold move 2480 360 mark trailing hold \
  release "$BTN_LEFT" mod none

check_hint() {
  local step=$1
  pointer_step "$step"
  "$UMBRIEL" settle > /dev/null
  grim -o HEADLESS-2 "$SHOT"
  local drawn
  drawn=$("$UMBRIEL_PIXEL_PROBE" "$SHOT" bbox 'r > 0.8 && g < 0.2 && b < 0.2')
  if [[ -z $drawn ]]; then
    echo "$step: no insert hint drawn over HEADLESS-2 fullscreen"
    exit 1
  fi
}

check_hint leading
check_hint middle
check_hint trailing
pointer_release
"$UMBRIEL" settle > /dev/null

echo "cross-output drag drew insert hints above fullscreen across leading, middle, and trailing zones"
