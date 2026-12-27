# Dock estilo macOS para Omarchy

Un clon del dock nativo de Omarchy (`omarchy.dock`) con otro aspecto:

- Iconos más grandes y ampliación al pasar el puntero, como en un Mac.
- Bandeja redondeada con borde y un punto bajo las apps abiertas.
- Iconos fijos, que no cambian con el tema.
- Se esconde solo mientras una ventana lo pisa.
- En «siempre visible» reserva su franja: las ventanas en mosaico y
  maximizadas terminan encima del dock en vez de meterse debajo.

Probado con Omarchy 4.6.3. Depende de piezas internas del shell, así que otra
versión puede romperlo.

## Instalar en otro equipo

```bash
omarchy plugin add https://github.com/jatolimon/omarchy-dock-macos.git --enable
```

```bash
~/.config/omarchy/plugins/pablo.dock/setup.sh
```

El script activa el plugin, pone el juego de iconos `Original`, el fondo de
cristal y la visibilidad `first-app`, ancla las apps de `pins.txt` y reinicia el
shell. Con `--no-pins` deja las apps ancladas del equipo como estén.

## Actualizar

```bash
omarchy plugin update pablo.dock
```

```bash
omarchy restart shell
```

El shell no carga el código nuevo del dock hasta que se reinicia.

## Quitar

```bash
omarchy plugin remove pablo.dock
```

Vuelve el dock de serie.

## Cambiar iconos

`icons.json` asigna un icono a cada app, por su id de escritorio. El valor puede
ser:

- Un archivo de la carpeta `icons`, en SVG o PNG: `"folio": "files.svg"`.
- Un icono que la propia app instala en `/usr/share/icons`, con el prefijo
  `system:`: `"firefox": "system:hicolor/128x128/apps/firefox.png"`.

Las apps que no nombra muestran su propio icono, y también las que apuntan a un
icono del sistema que no existe en ese equipo. El archivo se lee al momento, sin
reiniciar el shell.

El anclaje genérico `omarchy-browser` lleva el icono de Firefox si Firefox está
instalado, aunque el navegador por defecto del equipo sea otro.

## Qué cambia respecto al dock nativo

- `DockWindow.qml`: tamaños, ampliación, bandeja, punto de app abierta y la
  regla para esconderse.
- `Dock.qml`: como Omarchy da a un plugin clonado un acceso reducido, lee por
  su cuenta `~/.config/omarchy/shell.json` y mantiene su propia biblioteca de
  apps; también resuelve los iconos fijos.
- El resto de archivos son los del dock nativo sin tocar.

## Licencias

- El código es el del dock de [Omarchy](https://github.com/omacom/omarchy),
  con licencia MIT (archivo `LICENSE`). Los cambios de este repositorio se
  publican con la misma licencia.
- Los iconos de la carpeta `icons` vienen sin modificar del juego de iconos de
  [elementary](https://github.com/elementary/icons), con licencia GPL-3.0
  (archivo `icons/COPYING`). Solo cambia el nombre del archivo:

  | Archivo | Original en elementary |
  | --- | --- |
  | `terminal.svg` | `apps/128/utilities-terminal.svg` |
  | `files.svg` | `apps/128/system-file-manager.svg` |
  | `calculator.svg` | `apps/128/accessories-calculator.svg` |
  | `editor.svg` | `apps/128/accessories-text-editor.svg` |
  | `music.svg` | `categories/48/applications-multimedia.svg` |
  | `games.svg` | `categories/48/applications-games.svg` |

- Los logos de Firefox y Thunderbird no van incluidos: el dock usa los que
  instala cada app en el sistema.
