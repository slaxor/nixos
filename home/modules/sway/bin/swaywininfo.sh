# shellcheck shell=bash

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  set -euo pipefail
  # Let the user click a window/region via slurp
  geom="$(swaymsg -t get_tree |
    jq -r '.. | select(.pid? and .visible?) | "\(.rect.x),\(.rect.y) \(.rect.width)x\(.rect.height) \(.app_id // .window_properties.class // "unknown")"' |
    slurp -f '%x %y %w %h')"

  read -r x y w h <<<"${geom}"

  swaymsg -t get_tree | jq --argjson x "${x}" --argjson y "${y}" --argjson w "${w}" --argjson h "${h}" '
        .. | select(.pid? and .visible?
          and .rect.x == $x
          and .rect.y == $y
          and .rect.width == $w
          and .rect.height == $h)
        | {
            name,
            app_id,
            pid,
            window_properties,
            rect,
            floating: (.type == "floating_con"),
            focused,
            shell
          }'
fi
