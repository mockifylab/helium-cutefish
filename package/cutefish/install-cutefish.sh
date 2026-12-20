#!/usr/bin/env bash
# Copyright 2026 The Helium Authors
# You can use, redistribute, and/or modify this source code under
# the terms of the GPL-3.0 license that can be found in the LICENSE file.
#
# Installs the Cutefish Edition from a tarball produced by package-cutefish.sh,
# without needing debbuild or appimagetool.  Everything it writes is recorded in
# an install manifest so "uninstall" removes exactly those paths.
#
#   ./package/cutefish/install-cutefish.sh install build/release/helium-cutefish-<ver>-x86_64_linux.tar.xz
#   ./package/cutefish/install-cutefish.sh uninstall
#
# PREFIX defaults to /usr/local; set PREFIX="$HOME/.local" for a user install.
# A user install does not get the AppArmor profile (it needs root) and Chromium
# will only sandbox if the unprivileged-userns sysctl allows it.
#
set -euo pipefail

PREFIX="${PREFIX:-/usr/local}"
BASE="$PREFIX/helium-cutefish"
MANIFEST="$BASE/install-manifest.txt"

usage() {
    echo "usage: $0 {install <tarball> | uninstall}" >&2
    exit 1
}

refresh_caches() {
    command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$PREFIX/share/applications" || :
    command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q -t -f "$PREFIX/share/icons/hicolor" || :
}

install_from_tarball() {
    local tarball="$1"
    [ -f "$tarball" ] || { echo "error: no such tarball: $tarball" >&2; exit 1; }
    command -v tar >/dev/null 2>&1 || { echo "error: tar is required" >&2; exit 1; }

    local stage
    stage="$(mktemp -d)"
    trap 'rm -rf "$stage"' EXIT

    tar -xf "$tarball" -C "$stage"
    local root
    root="$(find "$stage" -mindepth 1 -maxdepth 1 -type d | head -n 1)"
    [ -n "$root" ] || { echo "error: tarball has no top-level directory" >&2; exit 1; }

    mkdir -p "$BASE" \
             "$PREFIX/bin" \
             "$PREFIX/share/applications" \
             "$PREFIX/share/metainfo"

    cp -a "$root"/. "$BASE"/
    : > "$MANIFEST"
    echo "$BASE" >> "$MANIFEST"
    echo "$PREFIX/bin/helium-cutefish" >> "$MANIFEST"
    echo "$PREFIX/share/applications/com.cutefish.helium.desktop" >> "$MANIFEST"
    echo "$PREFIX/share/metainfo/com.cutefish.helium.metainfo.xml" >> "$MANIFEST"

    ln -sfn "$BASE/helium-cutefish-wrapper" "$PREFIX/bin/helium-cutefish"
    install -m 644 "$BASE/com.cutefish.helium.desktop" "$PREFIX/share/applications/"
    install -m 644 "$BASE/com.cutefish.helium.metainfo.xml" \
        "$PREFIX/share/metainfo/com.cutefish.helium.metainfo.xml"

    while read -r icon; do
        local target="$PREFIX/share/icons/$icon"
        mkdir -p "$(dirname "$target")"
        cp "$root/icons/$icon" "$target"
        echo "$target" >> "$MANIFEST"
    done < <(cd "$root/icons" && find hicolor -type f | sort)

    refresh_caches

    if [ "$(id -u)" = 0 ] && command -v apparmor_parser >/dev/null 2>&1 \
            && [ -d /etc/apparmor.d ]; then
        install -m 644 "$BASE/apparmor.cfg" /etc/apparmor.d/helium-cutefish-bin \
            && apparmor_parser -r -W -T /etc/apparmor.d/helium-cutefish-bin || :
        echo "installed /etc/apparmor.d/helium-cutefish-bin"
    else
        echo "note: skipped the AppArmor profile (needs root and apparmor_parser)"
    fi

    echo "installed into $BASE"
    echo "launcher: $PREFIX/bin/helium-cutefish"
}

uninstall() {
    [ -f "$MANIFEST" ] || { echo "error: no install manifest at $MANIFEST" >&2; exit 1; }

    # Remove deepest paths first so directories come before their contents.
    while read -r path; do
        if [ -d "$path" ] && ! [ -L "$path" ]; then
            rm -rf "$path"
        else
            rm -f "$path"
        fi
    done < <(sort -r "$MANIFEST")

    find "$PREFIX/share/icons/hicolor" -type d -empty -delete 2>/dev/null || :
    refresh_caches

    if [ -f /etc/apparmor.d/helium-cutefish-bin ]; then
        command -v apparmor_parser >/dev/null 2>&1 && apparmor_parser -R /etc/apparmor.d/helium-cutefish-bin || :
        rm -f /etc/apparmor.d/helium-cutefish-bin
    fi

    echo "removed $BASE and its desktop integration"
    echo "your profile in ~/.config/net.imput.helium was left untouched"
}

case "${1:-}" in
    install)   shift; install_from_tarball "${1:-}";;
    uninstall) uninstall;;
    *) usage;;
esac
