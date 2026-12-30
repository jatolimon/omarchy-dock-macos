#!/bin/bash

# The icons a user picks for apps on the dock, from the dock's right-click menu.
#
#   dock-icon.sh find <key> [name...]   Look for alternatives to an app's icon
#                                       and print them as JSON.
#   dock-icon.sh choose <key> <file>    Use one of the alternatives found.
#   dock-icon.sh import <key> [file]    Use an image of the user's own, asked
#                                       for with a file chooser when not given.
#   dock-icon.sh reset <key>            Go back to the icon the dock comes with.
#
# <key> is the app's dock key, its desktop id. The choices are kept per machine
# in ~/.config/pablo-dock, outside the plugin folder, so updating the plugin
# never meets a change of the user's.
#
# Alternatives come from a fixed list of icon packs: those installed here, and
# five public ones (Papirus, Tela, Kora, Colloid and Homarr's Dashboard Icons) asked over HTTPS for a file by the app's icon name. Nothing
# downloaded is shown as it came: each is checked, then drawn to a PNG, and the
# dock only ever loads that PNG.
#
# Exit status: 0 done, 2 cancelled, 3 not an image that can be used, 1 other.

set -euo pipefail
export LC_ALL=C

PLUGIN_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
USER_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/pablo-dock"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/pablo-dock"

SIZE=256
MAX_RESULTS=6
MAX_NAMES=6
MAX_DOWNLOAD=$((1024 * 1024))
MAX_IMPORT=$((8 * 1024 * 1024))
# How long a search may go on asking, in seconds, and how long its results are
# kept before the packs are asked again.
SEARCH_SECONDS=12
CACHE_DAYS=7

# label|where its app icons are. Remote ones are asked for <where><name>.svg.
REMOTE_SOURCES=(
  "Papirus|https://raw.githubusercontent.com/PapirusDevelopmentTeam/papirus-icon-theme/master/Papirus/64x64/apps/"
  "Tela|https://raw.githubusercontent.com/vinceliuice/Tela-icon-theme/master/src/scalable/apps/"
  "Kora|https://raw.githubusercontent.com/bikass/kora/master/kora/apps/scalable/"
  "Colloid|https://raw.githubusercontent.com/vinceliuice/Colloid-icon-theme/main/src/apps/scalable/"
  "Homarr|https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/svg/"
)
LOCAL_SOURCES=(
  "WhiteSur|/usr/share/icons/WhiteSur/apps/scalable/"
  "elementary|/usr/share/icons/elementary/apps/128/"
)

# The folder a command works in, cleared away however it ends.
WORK=""
trap '[[ -z $WORK ]] || rm -rf "$WORK"' EXIT

fail() {
  echo "dock-icon.sh: $*" >&2
  exit 1
}

valid_key() {
  [[ $1 =~ ^[A-Za-z0-9][A-Za-z0-9\ ._+-]{0,127}$ ]]
}

valid_name() {
  [[ $1 =~ ^[A-Za-z0-9][A-Za-z0-9._+-]{0,63}$ ]]
}

key_hash() {
  printf '%s' "$1" | sha256sum | cut -c1-16
}

# An SVG that draws only from itself: no script, and nothing fetched from
# another file or address.
svg_ok() {
  local file="$1"
  grep -q '<svg' "$file" || return 1
  ! grep -q -i -E '<script|<foreignObject|<iframe|<embed|<object|<!ENTITY|@import' "$file" || return 1
  ! grep -q -i -E "(href|src)[[:space:]]*=[[:space:]]*[\"'][[:space:]]*(https?:|ftp:|file:|/)" "$file" || return 1
  ! grep -q -i -E "url\([[:space:]]*[\"']?[[:space:]]*(https?:|ftp:|file:|/)" "$file" || return 1
}

render_svg() {
  timeout 15 rsvg-convert -w "$SIZE" -h "$SIZE" --keep-aspect-ratio -o "$2" "$1" 2>/dev/null && [[ -s $2 ]]
}

fetch() {
  local url="$1" out="$2"
  curl -sS -f --proto '=https' --max-redirs 0 --connect-timeout 3 --max-time 6 \
    --max-filesize "$MAX_DOWNLOAD" -o "$out" -- "$url" 2>/dev/null || return 1
  [[ -f $out ]] && (( $(stat -c %s "$out") <= MAX_DOWNLOAD ))
}

# The names to ask the packs for, from those the dock gives: each as it is, in
# lower case, without a reverse-DNS prefix, and with its words hyphenated.
search_names() {
  local name lower last hyphen
  for name in "$@"; do
    name="${name// /-}"
    valid_name "$name" || continue
    lower="${name,,}"
    last="${lower##*.}"
    hyphen=$(printf '%s' "${name##*.}" | sed -E 's/([a-z0-9])([A-Z])/\1-\2/g')
    printf '%s\n' "$name" "$lower" "$last" "${hyphen,,}"
  done | awk 'length($0) > 1 && !seen[$0]++' | head -n "$MAX_NAMES"
}

# One pack's icon for the app, drawn to <work>/<label>.png. A pack kept in git
# gives a link to another icon as a file holding that icon's name.
from_remote() {
  local label="$1" prefix="$2" work="$3"
  shift 3
  local name svg="$work/$label.svg" target
  for name in "$@"; do
    (( SECONDS < SEARCH_SECONDS )) || return 1
    fetch "$prefix$name.svg" "$svg" || continue
    if (( $(stat -c %s "$svg") < 200 )) && target=$(head -n 1 "$svg") && [[ $target =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*\.svg$ ]]; then
      fetch "$prefix$target" "$svg" || continue
    fi
    svg_ok "$svg" && render_svg "$svg" "$work/$label.png" && return 0
  done
  return 1
}

from_local() {
  local label="$1" dir="$2" work="$3"
  shift 3
  local name ext
  for name in "$@"; do
    for ext in svg png; do
      [[ -f $dir$name.$ext ]] || continue
      if [[ $ext == svg ]]; then
        render_svg "$dir$name.svg" "$work/$label.png" && return 0
      else
        cp -- "$dir$name.png" "$work/$label.png" && return 0
      fi
    done
  done
  return 1
}

print_results() {
  local dir="$1" file label args=()
  shopt -s nullglob
  for file in "$dir"/[0-9]-*.png; do
    label="${file##*/}"
    label="${label#*-}"
    args+=("$file" "${label%.png}")
  done
  shopt -u nullglob
  jq -c -n '$ARGS.positional as $a | [range(0; $a | length; 2) | {file: $a[.], source: $a[. + 1]}]' --args "${args[@]}"
}

cmd_find() {
  local key="$1"
  shift
  command -v rsvg-convert >/dev/null || fail "rsvg-convert is needed to draw the icons"
  local names=()
  mapfile -t names < <(search_names "$@" "$key")
  local dir="$CACHE_DIR/$(key_hash "$key")"
  local stamp="$dir/names"

  if [[ -f $stamp && $(cat "$stamp") == "${names[*]}" && -n $(find "$stamp" -mtime -"$CACHE_DAYS" 2>/dev/null) ]]; then
    print_results "$dir"
    return 0
  fi

  rm -rf "$dir"
  mkdir -p "$dir"
  local work
  work=$(mktemp -d "$CACHE_DIR/.find.XXXXXX")
  WORK="$work"

  local source label where
  if (( ${#names[@]} > 0 )); then
    for source in "${REMOTE_SOURCES[@]}"; do
      label="${source%%|*}"
      where="${source#*|}"
      from_remote "$label" "$where" "$work" "${names[@]}" &
    done
    for source in "${LOCAL_SOURCES[@]}"; do
      label="${source%%|*}"
      where="${source#*|}"
      from_local "$label" "$where" "$work" "${names[@]}" &
    done
    wait || true
  fi

  # In the order the packs are listed, and one of each picture: packs share
  # some icons.
  local count=0 sum seen=" "
  for source in "${REMOTE_SOURCES[@]}" "${LOCAL_SOURCES[@]}"; do
    label="${source%%|*}"
    [[ -s $work/$label.png ]] || continue
    sum=$(sha256sum "$work/$label.png" | cut -c1-32)
    [[ $seen != *" $sum "* ]] || continue
    seen+="$sum "
    mv "$work/$label.png" "$dir/$count-$label.png"
    count=$((count + 1))
    (( count < MAX_RESULTS )) || break
  done

  printf '%s' "${names[*]}" >"$stamp"
  print_results "$dir"
}

# Makes <png> the icon of <key>: a copy under a name of its own, so the dock
# sees a new file rather than a changed one, and the choice written down.
install_icon() {
  local key="$1" png="$2"
  mkdir -p "$USER_DIR/icons"
  local name
  name="$(key_hash "$key")-$(sha256sum "$png" | cut -c1-8).png"
  cp -- "$png" "$USER_DIR/icons/$name"
  write_choice "$key" "$name"
}

write_choice() {
  local key="$1" name="$2" json="$USER_DIR/icons.json" old="" next
  mkdir -p "$USER_DIR"
  if [[ -f $json ]] && jq -e 'type == "object"' "$json" >/dev/null 2>&1; then
    old=$(jq -r --arg k "$key" '.[$k] // empty' "$json")
  else
    [[ ! -f $json ]] || cp -- "$json" "$json.bak"
    echo '{}' >"$json"
  fi
  if [[ -n $name ]]; then
    next=$(jq --arg k "$key" --arg v "$name" '.[$k] = $v' "$json")
  else
    next=$(jq --arg k "$key" 'del(.[$k])' "$json")
  fi
  # Written in place: the dock watches this file.
  printf '%s\n' "$next" >"$json"
  if [[ -n $old && $old != "$name" && $old =~ ^[A-Za-z0-9][A-Za-z0-9._-]*\.png$ ]]; then
    jq -e --arg v "$old" 'any(.[]; . == $v)' "$json" >/dev/null || rm -f -- "$USER_DIR/icons/$old"
  fi
}

cmd_choose() {
  local key="$1" file="$2" real
  real=$(realpath -e -- "$file" 2>/dev/null) || fail "no such file: $file"
  [[ $real == "$(realpath -m -- "$CACHE_DIR")"/* ]] || fail "not one of the alternatives found: $file"
  [[ $(file -b --mime-type -- "$real") == image/png ]] || fail "not a PNG: $file"
  install_icon "$key" "$real"
}

cmd_import() {
  local key="$1" path="${2:-}"
  if [[ -z $path ]]; then
    path=$(python3 -I "$PLUGIN_DIR/pick-file.py" "${DOCK_ICON_TITLE:-Choose an icon}" "${DOCK_ICON_FILTER:-Images}") || exit 2
  fi
  [[ -f $path && -r $path ]] || exit 3
  (( $(stat -L -c %s -- "$path") <= MAX_IMPORT )) || exit 3

  mkdir -p "$CACHE_DIR"
  local work
  work=$(mktemp -d "$CACHE_DIR/.import.XXXXXX")
  WORK="$work"

  local mime ext=""
  mime=$(file -L -b --mime-type -- "$path")
  case "$mime" in
  image/png) ext=png ;;
  image/jpeg) ext=jpg ;;
  image/webp) ext=webp ;;
  image/svg+xml | text/xml | application/xml | text/plain | text/html) [[ ${path,,} == *.svg ]] && ext=svg ;;
  esac
  [[ -n $ext ]] || exit 3
  cp -L -- "$path" "$work/in.$ext"

  if [[ $ext == svg ]]; then
    command -v rsvg-convert >/dev/null || exit 3
    svg_ok "$work/in.svg" && render_svg "$work/in.svg" "$work/out.png" || exit 3
  elif command -v magick >/dev/null; then
    # Fitted into a square, as the dock's slots are, and nothing kept but the
    # picture.
    timeout 20 magick "$work/in.$ext[0]" -auto-orient -resize "${SIZE}x${SIZE}" -background none \
      -gravity center -extent "${SIZE}x${SIZE}" -strip "png:$work/out.png" 2>/dev/null || exit 3
  elif [[ $ext == png ]]; then
    cp -- "$work/in.png" "$work/out.png"
  else
    exit 3
  fi
  [[ -s $work/out.png ]] || exit 3
  install_icon "$key" "$work/out.png"
}

cmd_reset() {
  write_choice "$1" ""
}

command="${1:-}"
key="${2:-}"
case "$command" in
find | choose | import | reset) ;;
-h | --help | "")
  sed -n '3,11p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  exit 0
  ;;
*) fail "unknown command: $command" ;;
esac
valid_key "$key" || fail "not an app's dock key: $key"
shift 2
command -v jq >/dev/null || fail "jq is needed"
mkdir -p "$CACHE_DIR"

case "$command" in
find) cmd_find "$key" "$@" ;;
choose)
  (( $# == 1 )) || fail "choose takes the app's key and one of the files found"
  cmd_choose "$key" "$1"
  ;;
import) cmd_import "$key" "${1:-}" ;;
reset) cmd_reset "$key" ;;
esac
