#!/usr/bin/env bash
# Desktop scrolling drop targets follow niri's nearest-boundary Voronoi selection and uniform 150px outer-edge
# half-width clamping without teleporting off-screen at strip edges.
set -euo pipefail
source "$UMBRIEL_HARNESS_LIB"

readonly BTN_LEFT=272
readonly OUTPUT_W=1280
readonly OUTPUT_H=720
readonly SHOT="$UMBRIEL_RUNTIME_DIR/niri-insert-hint.png"
readonly POINTER="${UMBRIEL_POINTER_CLIENT:-./build-debug/tests/pointer-client}"

pointer() {
  "$POINTER" "$OUTPUT_W" "$OUTPUT_H" "$@"
}

spawn_client() {
  foot --config=/dev/null --override=colors-dark.background=000000 \
    --title="niri-hint-$1" sh -c 'sleep 120' > /dev/null 2>&1 &
  await_window "niri-hint-$1"
}

cat >> "$UMBRIEL_CONFIG" <<'EOF'

[colors]
insert_hint = "#FF0000FF"

[appearance]
drag_opacity = 0.0

[animation]
enabled = false

[layout.scrolling]
default_extent_fraction = 0.5
center_underfull_strip = false
center_focused = "never"
EOF
"$UMBRIEL" msg config-reload > /dev/null

# 1. Single remaining column (50% wide at x=10..634, y=10..710):
#    - Corner top-left at (120, 30): closer to top edge (20px) than left edge (110px) -> horizontal top stack hint.
#    - Side at (30, 300): closer to left edge (20px) than top/bottom -> 150px vertical left-edge hint [0..150].
spawn_client a
spawn_client b
"$UMBRIEL" settle
"$UMBRIEL" msg window-focus "$(window_by_title niri-hint-a | jq -r '.id')" > /dev/null
"$UMBRIEL" settle

read -r ax ay aw ah < <(window_by_title niri-hint-a | jq -r '"\(.x) \(.y) \(.w) \(.h)"')
start_x=$((ax + aw / 2))
start_y=$((ay + ah / 2))

"$UMBRIEL" clock-freeze
pointer_hold "$OUTPUT_W" "$OUTPUT_H" mod logo move "$start_x" "$start_y" press "$BTN_LEFT" \
  -- move 120 30 mark top_corner hold move 30 300 mark left_edge hold release "$BTN_LEFT" mod none

pointer_step top_corner
"$UMBRIEL" clock-advance 200 > /dev/null
grim "$SHOT"
top_bbox=$("$UMBRIEL_PIXEL_PROBE" "$SHOT" bbox 'r > 0.8 && g < 0.2 && b < 0.2')
read -r tx ty tw th <<< "$top_bbox"
if (( tw <= th || ty > 20 || th < 120 || th > 180 )); then
  echo "top corner did not pick horizontal stack hint: $top_bbox"
  pointer_release
  exit 1
fi

pointer_step left_edge
"$UMBRIEL" clock-advance 200 > /dev/null
grim "$SHOT"
left_bbox=$("$UMBRIEL_PIXEL_PROBE" "$SHOT" bbox 'r > 0.8 && g < 0.2 && b < 0.2')
read -r lx ly lw lh <<< "$left_bbox"
if (( lh <= lw || lx != 0 || lw < 130 || lw > 170 )); then
  echo "left edge did not clamp column hint to 150px wide strip: $left_bbox"
  pointer_release
  exit 1
fi

pointer_release
"$UMBRIEL" clock-resume
"$UMBRIEL" settle

# 2. Scrolled 4-column strip [0, 1, 2, 3] viewing [2, 3]: dragging near the left screen edge (x=20)
#    must insert before visible column 2 instead of teleporting off-screen to column 0.
spawn_client c
spawn_client d
"$UMBRIEL" settle
"$UMBRIEL" msg window-focus "$(window_by_title niri-hint-d | jq -r '.id')" > /dev/null
"$UMBRIEL" settle

read -r dx dy dw dh < <(window_by_title niri-hint-d | jq -r '"\(.x) \(.y) \(.w) \(.h)"')
pointer mod logo move "$((dx + dw / 2))" "$((dy + dh / 2))" press "$BTN_LEFT" \
  move 20 360 release "$BTN_LEFT" mod none
"$UMBRIEL" settle

col_d=$(window_by_title niri-hint-d | jq '.column')
col_c=$(window_by_title niri-hint-c | jq '.column')
if (( col_d == 0 || col_d >= col_c )); then
  echo "left screen edge teleported to column $col_d instead of placing before visible column $col_c"
  exit 1
fi

echo "niri-style Voronoi selection, 150px outer-edge clamping, and non-teleporting edge drop verified"
