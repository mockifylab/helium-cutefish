#!/usr/bin/env bash
# Renders the Cutefish Edition screenshots from a real build.
#
# What this needs, and why each piece is here:
#
#   * Xvfb            - a display to draw on.
#   * openbox         - Chromium only enables its custom (client-side) frame when
#                       the window manager supports _NET_WM_MOVERESIZE and is not
#                       a known tiler; ui/base/x/x11_util.cc:GetCustomFramePrefDefault().
#                       Without any WM at all, even stock Chromium draws no caption
#                       buttons, so a plain Xvfb session would not show the frame.
#   * dbus-daemon     - the session bus that //ui/cutefish/cutefish_settings.cc
#                       looks on for org.cutefish.Services.
#   * cf_appearance.py- a stand-in for cutefish-services serving the four
#                       Appearance properties, so dark mode can be flipped while
#                       the browser is running.
#
# Usage:
#   render_session.sh up            start Xvfb/bus/openbox/service
#   render_session.sh down          stop everything
#   render_session.sh shot NAME     capture the visible window to $OUT/NAME.png
#   render_session.sh set K=V ...   change an Appearance property and repaint
#   render_session.sh run DESKTOP   launch the bundle under a given desktop env
#
# Environment overrides:
#   BUNDLE  path to an unpacked helium-cutefish-*_linux directory
#   OUT     where to write PNGs (default /tmp/shots)
#   DEBIAN  desktop value for the edition pass (default Cutefish)
set -u

BUNDLE=${BUNDLE:-/tmp/bundle/helium-cutefish-0.23.4.1-x86_64_linux}
OUT=${OUT:-/tmp/shots}
DEBIAN=${DEBIAN:-Cutefish}
DISPLAY_NUM=${DISPLAY_NUM:-97}
BUS_SOCK=${BUS_SOCK:-/tmp/dbus-sock}
STATE=${STATE:-/tmp/cf-appearance.json}
UDD=${UDD:-/tmp/cap}
export DISPLAY=:$DISPLAY_NUM
export DBUS_SESSION_BUS_ADDRESS=unix:path=$BUS_SOCK/session

mkdir -p "$OUT" "$BUS_SOCK"

[ -x "$BUNDLE/helium" ] || { echo "no $BUNDLE/helium - set BUNDLE"; exit 1; }

service_up() {
    # python3-dbus / python3-gi are only importable under the distro interpreter
    # on Ubuntu 22.04, where the default python3 is a newer build.
    local py=/usr/bin/python3.10
    [ -x "$py" ] || py=$(command -v python3)
    "$py" "$(dirname "$0")/cf_appearance.py" >/tmp/cfservice.log 2>&1 &
    echo "appearance service pid $! (log /tmp/cfservice.log)"
}

case "${1:-}" in
up)
    pgrep -f "Xvfb :$DISPLAY_NUM" >/dev/null || \
        Xvfb :"$DISPLAY_NUM" -screen 0 1600x1000x24 -dpi 96 >/tmp/xvfb.log 2>&1 &
    pgrep -f "dbus-daemon.*$BUS_SOCK/session" >/dev/null || \
        dbus-daemon --session --address="unix:path=$BUS_SOCK/session" \
            --nofork --nopidfile >/tmp/dbus.log 2>&1 &
    sleep 1
    pgrep -x openbox >/dev/null || openbox >/tmp/openbox.log 2>&1 &
    pgrep -f cf_appearance.py >/dev/null || service_up
    sleep 1
    dbus-send --session --dest=org.freedesktop.DBus \
        /org/freedesktop/DBus org.freedesktop.DBus.NameHasOwner \
        string:org.cutefish.Services | tail -1
    ;;

down)
    pkill -f "user-data-dir=$UDD" 2>/dev/null
    pkill -f cf_appearance.py 2>/dev/null
    pkill -x openbox 2>/dev/null
    echo "stopped browser, appearance service, openbox"
    ;;

run)
    desktop=${2:-$DEBIAN}
    pkill -f "user-data-dir=$UDD" 2>/dev/null; sleep 4
    rm -rf "$UDD"; mkdir -p "$UDD"
    setsid env XDG_CURRENT_DESKTOP="$desktop" DESKTOP_SESSION="$desktop" \
        XDG_SESSION_DESKTOP="$desktop" \
        "$BUNDLE/helium" --no-sandbox --test-type --disable-gpu --no-first-run \
        --user-data-dir="$UDD" --window-size=1280x800 --window-position=40,30 \
        --new-window "https://example.com" "https://utopia.fish" \
        "https://gethelium.org" >/tmp/cap.log 2>&1 &
    sleep 18
    wid=$(xdotool search --onlyvisible --class helium | tail -1)
    xdotool windowactivate "$wid" 2>/dev/null
    echo "$wid" > /tmp/cap.wid
    echo "window $wid: $(xdotool getwindowgeometry "$wid" | tr '\n' ' ')"
    ;;

shot)
    wid=$(cat /tmp/cap.wid 2>/dev/null)
    [ -n "${wid:-}" ] || { echo "run it first"; exit 1; }
    import -window "$wid" "$OUT/$2.png"
    identify -format "%f %wx%h\n" "$OUT/$2.png"
    ;;

set)
    shift
    [ -f "$STATE" ] || echo '{}' > "$STATE"
    python3 -c "
import json,sys
d=json.load(open('$STATE'))
for kv in sys.argv[1:]:
    k,v=kv.split('=',1)
    d[k]=json.loads(v)
json.dump(d,open('$STATE','w'),indent=1)
print('state',d)
" "$@"
    # The stand-in re-reads the file and emits PropertiesChanged, which is what
    # CutefishSettings::StartWatching() listens for.
    dbus-send --session --dest=org.cutefish.Services \
        /org/cutefish/Services/Appearance \
        org.cutefish.Services.Appearance.Refresh >/dev/null
    echo "emitted PropertiesChanged"
    ;;

*)
    awk 'NR>1 && /^#/ {sub(/^# ?/,""); print; next} !/^#/ {exit}' "$0"
    ;;
esac
