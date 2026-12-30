#!/usr/bin/env python3
"""Ask the desktop's file chooser for one image and print its path.

Usage: pick-file.py [title] [filter label]

Goes through the desktop portal, so the chooser is whichever the session has.
Exits 0 with the path on standard output, or 2 when nothing was chosen.
"""

import sys

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

PATTERNS = ["*.png", "*.svg", "*.jpg", "*.jpeg", "*.webp"]


def main():
    title = sys.argv[1] if len(sys.argv) > 1 else "Choose an icon"
    label = sys.argv[2] if len(sys.argv) > 2 else "Images"

    bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    token = "pablodock%d" % GLib.random_int_range(1, 1 << 30)
    sender = bus.get_unique_name()[1:].replace(".", "_")
    handle = "/org/freedesktop/portal/desktop/request/%s/%s" % (sender, token)

    loop = GLib.MainLoop()
    chosen = []

    def on_response(_bus, _sender, _path, _interface, _signal, parameters):
        code, values = parameters.unpack()
        if code == 0:
            chosen.extend(values.get("uris", []))
        loop.quit()

    # Subscribed before the call, so an answer that comes at once is not missed.
    bus.signal_subscribe(
        "org.freedesktop.portal.Desktop",
        "org.freedesktop.portal.Request",
        "Response",
        handle,
        None,
        Gio.DBusSignalFlags.NONE,
        on_response,
    )

    globs = [(0, pattern) for pattern in PATTERNS + [p.upper() for p in PATTERNS]]
    options = {
        "handle_token": GLib.Variant("s", token),
        "multiple": GLib.Variant("b", False),
        "filters": GLib.Variant("a(sa(us))", [(label, globs)]),
    }
    try:
        bus.call_sync(
            "org.freedesktop.portal.Desktop",
            "/org/freedesktop/portal/desktop",
            "org.freedesktop.portal.FileChooser",
            "OpenFile",
            GLib.Variant("(ssa{sv})", ("", title, options)),
            GLib.VariantType("(o)"),
            Gio.DBusCallFlags.NONE,
            -1,
            None,
        )
    except GLib.Error as error:
        print("pick-file.py: %s" % error.message, file=sys.stderr)
        return 1
    loop.run()

    for uri in chosen:
        path = Gio.File.new_for_uri(uri).get_path()
        if path:
            print(path)
            return 0
    return 2


if __name__ == "__main__":
    sys.exit(main())
