# Helium — Cutefish Edition: packaging and desktop integration

Everything here is downstream-only: none of it is part of upstream Helium, and
nothing here changes the browser binary.  The upstream guidelines in
`package/README.md` still apply; this directory adds a second, coinstallable
identity on top of them.

## Identity

| thing | upstream Helium | this edition |
| --- | --- | --- |
| package | `helium-bin` | `helium-cutefish-bin` |
| launcher | `/usr/bin/helium` | `/usr/bin/helium-cutefish` |
| install prefix | `/opt/helium` | `/opt/helium-cutefish` |
| desktop file | `helium.desktop` | `com.cutefish.helium.desktop` |
| app id | `net.imput.helium` | `com.cutefish.helium` |
| display name (`Name=`) | `Helium` | `Helium` |
| icon name | `helium` | `helium-cutefish` |
| AppArmor profile | `helium-bin` | `helium-cutefish-bin` |
| `CHROME_VERSION_EXTRA` | `deb` / `rpm` / `appimage` | `deb-cutefish` / `rpm-cutefish` / `appimage-cutefish` |

The engine binary inside the prefix is still called `helium`, because that is
what the build produces (`package/runtime-files.txt`) and renaming it would
break the `chrome` symlink and the crashpad handler path lookup.

`com.cutefish.helium` is a placeholder reverse-DNS id for side-by-side
installability.  It is not owned by imput and not owned by the Cutefish OS
project — repoint it at a domain you control before publishing the metainfo to
a distro metadata pool.

On a Cutefish desktop the profile directory is `~/.config/helium-cutefish`
(`data_dir_basename` in `chrome/common/chrome_paths_linux.cc` is switched by
`cutefish::IsCutefishDesktop()`, `patches/cutefish/linux/profile-directory.patch`),
so the edition can run side by side with stock Helium without sharing
bookmarks, extensions or Chromium's singleton socket.  On other desktops the
basename remains `net.imput.helium`, as upstream; `HELIUM_CONFIG_HOME` still
overrides the config directory and `--user-data-dir` overrides both.

## Files

- `com.cutefish.helium.desktop` — menu entry, MIME handlers, New Window /
  New Incognito Window actions.  `Name=Helium`: the launcher and the dock are
  supposed to read the application's name, and side-by-side installability comes
  from the file name, the app id and the binary, not from the display name.
  `StartupWMClass=Helium` is what the 0.23.4.1
  runtime actually reports (`xprop WM_CLASS` → `WM_CLASS(STRING) = "helium (…)
  ", "Helium"`).
- `com.cutefish.helium.metainfo.xml` — AppStream component.  Deliberately has no
  screenshots and no fake download URLs.
- `icons/hicolor/*/apps/helium-cutefish.png` (16, 22, 24, 32, 48, 64, 96, 128,
  256, 512) plus `icons/hicolor/scalable/apps/helium-cutefish.svg`.
- `make_icons.py` — rasterises the pure-vector `scalable/apps/helium-cutefish.svg`
  with `rsvg-convert` (fallbacks: inkscape, cairosvg, ImageMagick) into the ten
  PNG sizes.  `source/helium-cutefish-master.png` is the original raster sketch,
  kept for reference only.
- `helium-cutefish-wrapper.sh` — `/usr/bin/helium-cutefish` target.
- `helium-cutefish-wrapper-appimage.sh` — the AppImage `AppRun`.
- `apparmor.cfg` — `userns` profile for `/opt/helium-cutefish/helium`.
- `helium-cutefish-bin.spec` — one spec, built as .rpm by `rpmbuild` and as .deb
  by `debbuild` (`--define "debbuild 1"`), exactly like upstream's spec.
- `package-cutefish.sh` — build output → tarball + AppImage (+ .deb with `MAKE_DEB=1`).
- `mkdeb-cutefish.sh` — tarball → .deb.
- `docker-package-cutefish.sh` — runs `package-cutefish.sh` in the packager
  Docker image (same image as `package/docker-package.sh`); used by the GitHub
  Actions package job.
- `install-cutefish.sh` — tarball → `$PREFIX`, with an uninstall path.

## Building the packages

Requires a completed build (`scripts/build.sh`, i.e. `build/src/out/Default`):

```sh
VER=$(python3 helium-chromium/utils/helium_version.py \
        --tree helium-chromium --platform-tree . --print)   # version.txt
./package/cutefish/package-cutefish.sh                    # tarball + AppImage
MAKE_DEB=1 ./package/cutefish/package-cutefish.sh         # + .deb
rpmbuild -bb --define "version $VER" \
    package/cutefish/helium-cutefish-bin.spec             # + .rpm
```

Passing `--define "version"` matters: `mkdeb-cutefish.sh` does it and so should a
hand-run `rpmbuild`, because the spec's `%{version}` names the tarball it unpacks.
The `%{!?version: …}` line at the top of the spec is only the fallback and it does
drift; the real number is `version.txt`.

Outputs land in `build/release/`.  `appimagetool` and `debbuild` are optional;
the script says which one it skipped instead of failing.

## Installing

```sh
# .deb / .rpm — the package scripts do the desktop database, icon cache and
# AppArmor profile themselves:
sudo dpkg -i build/release/helium-cutefish-bin_${VER}-1_amd64.deb
sudo rpm -i build/release/helium-cutefish-bin-${VER}-1.x86_64.rpm

# or straight from the tarball:
sudo ./package/cutefish/install-cutefish.sh install \
    build/release/helium-cutefish-${VER}-x86_64_linux.tar.xz

# or the AppImage, no root at all:
chmod +x build/release/helium-cutefish-${VER}-x86_64.AppImage
./build/release/helium-cutefish-${VER}-x86_64.AppImage

# user-level install, no packaging tools:
PREFIX="$HOME/.local" ./package/cutefish/install-cutefish.sh install \
    build/release/helium-cutefish-${VER}-x86_64_linux.tar.xz
export PATH="$HOME/.local/bin:$PATH"
```

## Uninstalling

```sh
sudo dpkg -r helium-cutefish-bin            # .deb
sudo rpm -e helium-cutefish-bin             # .rpm  (%postun removes the profile)
sudo ./package/cutefish/install-cutefish.sh uninstall   # tarball install
```

Nothing removes `~/.config/helium-cutefish` (Cutefish sessions) or
`~/.config/net.imput.helium` (other desktops); delete them yourself if you want
the data gone.

## Cutefish-specific integration

The browser reads `org.cutefish.Services` (`/org/cutefish/Services/Appearance`,
interface `org.cutefish.Services.Appearance`) over the session bus at startup and
watches `PropertiesChanged` for the rest of the session
(`chromium/ui/cutefish/cutefish_settings.cc`, names taken from
`cutefish-toolkit/src/ui/appearance.cpp`).  `ui::CutefishSettings` also carries a
`continuousCorners` and a `coloredWindowControls` flag, both read from that
interface.

- On Cutefish OS: dark mode, accent colour, corner style and the coloured-caption
  hint are picked up live, and a change repaints without a restart.
- On any other Linux desktop: `cutefish::IsCutefishDesktop()` is false — it looks
  for "cutefish" in `XDG_CURRENT_DESKTOP`, `DESKTOP_SESSION` or
  `XDG_SESSION_DESKTOP` — so the bus is never contacted and stock Helium stays in
  charge.  Set one of those variables to `Cutefish` to exercise the styling
  somewhere else; the D-Bus lookups then fail and the toolkit defaults apply,
  which `VLOG(1)` reports as "org.cutefish.Services is not running".
- Without the Cutefish compositor there is no blur protocol Chromium can call
  (no `org.cutefish.Compositor`, no `ext_background_effect` in the tree), so the
  frosted translucency is a flat tint rather than a blurred one.
