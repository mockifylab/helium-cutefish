#!/usr/bin/python3.10
"""Stand-in for cutefish-services' org.cutefish.Services.Appearance.

Speaks exactly what ui/cutefish/cutefish_settings.cc expects: the standard
org.freedesktop.DBus.Properties GetAll/Get on /org/cutefish/Services/Appearance
plus PropertiesChanged emissions.  The four values are read from a JSON file so
a driver script can flip dark mode / coloured window controls while the browser
is running and watch it repaint.  A non-standard Refresh() method re-reads the
file and emits the signal.
"""
import json
import os

import dbus
import dbus.service
import dbus.mainloop.glib
from gi.repository import GLib

STATE = os.environ.get("CF_STATE", "/tmp/cf-appearance.json")
IFACE = "org.cutefish.Services.Appearance"
PATH = "/org/cutefish/Services/Appearance"

DEFAULTS = {
    "isDarkMode": False,
    "accentColor": 0,
    "continuousCorners": True,
    "coloredWindowControls": False,
}


def snapshot():
    try:
        with open(STATE) as handle:
            raw = json.load(handle)
    except (OSError, ValueError):
        raw = {}
    merged = dict(DEFAULTS)
    merged.update(raw)
    return {
        "isDarkMode": dbus.Boolean(bool(merged["isDarkMode"])),
        "accentColor": dbus.Int32(int(merged["accentColor"])),
        "continuousCorners": dbus.Boolean(bool(merged["continuousCorners"])),
        "coloredWindowControls": dbus.Boolean(bool(merged["coloredWindowControls"])),
    }


class Appearance(dbus.service.Object):
    @dbus.service.method(dbus.PROPERTIES_IFACE,
                         in_signature="s", out_signature="a{sv}",
                         async_callback_keyword="async_callback")
    def GetAll(self, interface_name="", **kwargs):
        if interface_name and interface_name != IFACE:
            return {}
        return snapshot()

    @dbus.service.method(dbus.PROPERTIES_IFACE,
                         in_signature="ss", out_signature="v",
                         async_callback_keyword="async_callback")
    def Get(self, interface_name="", property_name="", **kwargs):
        return snapshot()[property_name]

    @dbus.service.method(IFACE, in_signature="", out_signature="s")
    def Refresh(self):
        props = snapshot()
        self.PropertiesChanged(IFACE, props, [])
        print("emitted:", {k: bool(v) if k != "accentColor" else int(v)
                           for k, v in props.items()}, flush=True)
        return "ok"

    @dbus.service.signal(dbus.PROPERTIES_IFACE, signature="sa{sv}as")
    def PropertiesChanged(self, interface, changed, invalidated):
        pass


def main():
    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    bus = dbus.SessionBus()
    holder = dbus.service.BusName("org.cutefish.Services", bus)
    obj = Appearance(bus, PATH)
    loop = GLib.MainLoop()
    print("serving", IFACE, snapshot(), flush=True)
    try:
        loop.run()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
