#!/usr/bin/env bash
# Copyright 2026 The Helium Authors
# You can use, redistribute, and/or modify this source code under
# the terms of the GPL-3.0 license that can be found in the LICENSE file.
#
# Turns build/src/out/Default into a Cutefish Edition release: a .tar.xz, an
# AppImage and (with MAKE_DEB=1) a .deb.  This is package.sh with the branding
# changed - the file list, the stripping and the symbol zip are upstream's.
#
#   ./package/cutefish/package-cutefish.sh
#   MAKE_DEB=1 ./package/cutefish/package-cutefish.sh
#
set -euo pipefail

_current_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"
_root_dir="$(cd "$_current_dir/../.." && pwd)"
_build_dir="$_root_dir/build"
_release_dir="$_build_dir/release"
_out_dir="$_build_dir/src/out/Default"
_app_dir="$_release_dir/Helium-Cutefish.AppDir"

_app_name="helium-cutefish"
_version=$(python3 "$_root_dir/helium-chromium/utils/helium_version.py" \
                   --tree "$_root_dir/helium-chromium" \
                   --platform-tree "$_root_dir" \
                   --print)

_arch=$(cat "$_out_dir/args.gn" \
                | grep ^target_cpu \
                | tail -1 \
                | sed 's/.*=//' \
                | cut -d'"' -f2)

if [ "$_arch" = "x64" ]; then
    _arch="x86_64"
fi

_release_name="$_app_name-$_version-$_arch"
_tarball_name="${_release_name}_linux"
_tarball_dir="$_release_dir/$_tarball_name"

# The engine is still Helium, so the binary names inside the tarball are too.
_files="$(cat "$_root_dir/package/runtime-files.txt")"

if ! [ -d "$_out_dir" ]; then
    echo "error: no build output at $_out_dir" >&2
    echo "       run ./scripts/build.sh first (see docs/BUILDING.md)" >&2
    exit 1
fi

echo "assembling $_release_name"

rm -rf "$_tarball_dir"
mkdir -p "$_tarball_dir"

for file in $_files; do
    cp -r "$_out_dir/$file" "$_tarball_dir" &
done
wait

mkdir -p "$_tarball_dir/locales"
cp "$_out_dir/locales/"*.pak "$_tarball_dir/locales/"

cp "$_current_dir/com.cutefish.helium.desktop" "$_tarball_dir"
cp "$_current_dir/com.cutefish.helium.metainfo.xml" "$_tarball_dir"
cp "$_current_dir/apparmor.cfg" "$_tarball_dir"
cp "$_current_dir/helium-cutefish-wrapper.sh" "$_tarball_dir/helium-cutefish-wrapper"
chmod 755 "$_tarball_dir/helium-cutefish-wrapper"

# icons/hicolor is committed; regenerate with package/cutefish/make_icons.py
cp -r "$_current_dir/icons/hicolor" "$_tarball_dir/icons-hicolor"
mkdir -p "$_tarball_dir/icons"
mv "$_tarball_dir/icons-hicolor" "$_tarball_dir/icons/hicolor"

(cd "$_tarball_dir" && ln -sf helium chrome)

_syms_zip="$_release_dir/${_release_name}_symbols.zip"
rm -f "$_syms_zip"
find "$_tarball_dir" -type f -exec file {} + \
    | awk -F: '/ELF/ {print $1}' \
    | sed "s|^$_tarball_dir/||" \
    | (cd "$_out_dir" && zip -q "$_syms_zip" -@)

if command -v eu-strip >/dev/null 2>&1; then
    _strip_cmd=eu-strip
else
    _strip_cmd="strip --strip-unneeded"
fi

find "$_tarball_dir" -type f -exec file {} + \
    | awk -F: '/ELF/ {print $1}' \
    | xargs $_strip_cmd

_size="$(du -sk "$_tarball_dir" | cut -f1)"

pushd "$_release_dir"
TAR_PATH="$_release_dir/${_tarball_name}.tar.xz"
tar cf - "$_tarball_name" | xz -e9 > "$TAR_PATH"
popd
echo "wrote $TAR_PATH (${_size} KiB unpacked)"

if command -v appimagetool >/dev/null 2>&1; then
    echo "creating AppImage"
    rm -rf "$_app_dir"
    mkdir -p "$_app_dir/opt/helium-cutefish" \
             "$_app_dir/usr/share/icons/hicolor/256x256/apps"
    cp -r "$_tarball_dir"/* "$_app_dir/opt/helium-cutefish/"
    cp "$_current_dir/com.cutefish.helium.desktop" "$_app_dir"
    cp "$_current_dir/helium-cutefish-wrapper-appimage.sh" "$_app_dir/AppRun"
    chmod 755 "$_app_dir/AppRun"

    for out in "$_app_dir/helium-cutefish.png" \
               "$_app_dir/.DirIcon" \
               "$_app_dir/usr/share/icons/hicolor/256x256/apps/helium-cutefish.png"; do
        # .DirIcon is what a file manager and the Cutefish dock show for the
        # AppImage itself; the other two are the named icon the desktop entry
        # asks for, in the root and under the hicolor tree.
        cp "$_current_dir/icons/hicolor/256x256/apps/helium-cutefish.png" "$out"
    done

    # The name appimagetool records is what the desktop entry ends up showing, so
    # it is the user-facing name and not the package name: the AppImage file is
    # still helium-cutefish-<ver>-x86_64.AppImage because the output path is passed
    # explicitly, but a launcher, dock or AppImage pool lists it as plain Helium.
    export APPIMAGETOOL_APP_NAME="Helium"
    export VERSION="$_version"

    # zsync metadata needs a download URL for this AppImage, which only exists
    # once it is published somewhere.  Pass UPDATE_INFO to enable it.
    if [ -n "${UPDATE_INFO:-}" ]; then
        appimagetool -u "$UPDATE_INFO" "$_app_dir" "$_release_dir/$_release_name.AppImage" "$@"
    else
        appimagetool "$_app_dir" "$_release_dir/$_release_name.AppImage" "$@"
    fi
else
    echo "note: appimagetool not found, skipping the AppImage" >&2
fi

if [ "${MAKE_DEB:-0}" = 1 ]; then
    "$_current_dir/mkdeb-cutefish.sh" "$TAR_PATH"
fi

if [ -n "${SIGN_TARBALL:-}" ]; then
    gpg --batch --pinentry-mode loopback \
        --detach-sign --passphrase "$GPG_PASSPHRASE" \
        --output "$TAR_PATH.asc" "$TAR_PATH"
fi

rm -rf "$_tarball_dir" "$_app_dir"
ls -l "$_release_dir"
