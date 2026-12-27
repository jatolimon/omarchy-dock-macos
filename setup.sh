#!/bin/bash

# Deja este equipo con el dock estilo macOS tal como está en el original:
# activa el plugin, pone los ajustes que lo acompañan, ancla las mismas apps
# y reinicia el shell de Omarchy para que cargue el código.
#
# Se ejecuta después de instalar el plugin:
#   omarchy plugin add https://github.com/jatolimon/omarchy-dock-macos.git --enable
#   ~/.config/omarchy/plugins/pablo.dock/setup.sh
#
# Se puede repetir las veces que haga falta, por ejemplo tras
# `omarchy plugin update pablo.dock`.

set -euo pipefail

PLUGIN_ID="pablo.dock"
TESTED_VERSION="4.6.3"
PLUGIN_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

usage() {
  cat <<USAGE
Uso: setup.sh [--no-pins]

  --no-pins   No toca las apps ancladas de este equipo.
USAGE
}

fail() {
  echo "setup.sh: $*" >&2
  exit 1
}

apply_pins=1
for arg in "$@"; do
  case "$arg" in
  --no-pins) apply_pins=0 ;;
  -h | --help)
    usage
    exit 0
    ;;
  *) fail "opción desconocida: $arg" ;;
  esac
done

command -v omarchy >/dev/null || fail "este equipo no tiene Omarchy"
command -v jq >/dev/null || fail "falta jq"

expected="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins/$PLUGIN_ID"
[[ $PLUGIN_DIR == "$expected" ]] ||
  fail "el plugin tiene que estar en $expected (está en $PLUGIN_DIR)"

# El dock se apoya en piezas internas del shell de Omarchy, que pueden cambiar
# de una versión a otra.
version=$(omarchy version 2>/dev/null || true)
if [[ $version != "$TESTED_VERSION"* ]]; then
  echo "Aviso: probado con Omarchy $TESTED_VERSION y este equipo tiene ${version:-una versión desconocida}." >&2
  echo "       Si el dock no aparece, vuelve al de serie con: omarchy plugin remove $PLUGIN_ID" >&2
fi

if ! omarchy plugin list --json | jq -e --arg id "$PLUGIN_ID" 'any(.[]; .id == $id and .enabled)' >/dev/null; then
  omarchy plugin enable "$PLUGIN_ID"
fi

# Las apps que icons.json no nombra muestran su propio icono con este juego.
omarchy icons set Original
omarchy dock background glassy
# En este dock, "first-app" lo esconde solo mientras una ventana lo pisa.
omarchy dock visibility first-app

if (( apply_pins )) && [[ -f $PLUGIN_DIR/pins.txt ]]; then
  pins=()
  while IFS= read -r line; do
    [[ -n $line && $line != \#* ]] && pins+=("$line")
  done <"$PLUGIN_DIR/pins.txt"
  (( ${#pins[@]} == 0 )) || omarchy dock pinned "${pins[@]}"
fi

# Guardar los archivos no basta para que el shell cargue el código del dock.
omarchy restart shell

echo "Dock listo. Lleva el puntero al borde inferior si no lo ves."
