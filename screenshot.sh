#!/bin/sh
dir="$HOME/Pictures/Screenshots"
mkdir -p "$dir"
file="$dir/$(date +%Y-%m-%d_%H-%M-%S).jpg"

case "$1" in
  region)
    geom=$(slurp) || exit 0   # Esc при выборе = отмена, без ошибок
    grim -t jpeg -q 90 -g "$geom" "$file" ;;
  output)
    mon=$(hyprctl monitors -j | jq -r '.[] | select(.focused) | .name')
    grim -t jpeg -q 90 -o "$mon" "$file" ;;
  *)
    grim -t jpeg -q 90 "$file" ;;
esac

[ -s "$file" ] || exit 1

wl-copy -t image/jpeg < "$file"
notify-send -i "$file" -a Screenshot "Скриншот сохранён" "$file"
