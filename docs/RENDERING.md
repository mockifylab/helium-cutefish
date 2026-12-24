# How these screenshots were rendered

Every image in `docs/screenshots/` is labelled here with what it actually is,
because a screenshot of a browser is easy to fake and hard to verify.

## 1. Real renders of this edition (10–14)

`10`–`13` below were re-shot on 2026-12-24 from the **newest** binaries — release
`0.23.4.1-cutefish-b2`, build run 51499650624, `cutefish-edition` at `4b12c1a` with
`helium-chromium` at `54fdfe6`, i.e. the first build that carries
`linux/native-frame-theme.patch`. They are not mock-ups, not the upstream binary, and
not an injected stylesheet. `14-tabstrip-ab.png` is still from the previous binaries
and is listed as such below.

| file | what it shows | how |
| --- | --- | --- |
| `10-window-light.png` | three tabs, toolbar, page content, light; **leading-edge caption plates and the rounded frame** | `BUNDLE=/tmp/bundle-b2/helium-cutefish-0.23.4.1-x86_64_linux render_session.sh up`, `run Cutefish`, `set isDarkMode=false`, `shot` |
| `11-window-dark.png` | same session, dark | relaunched with `isDarkMode=true` already in the service state, so dark is applied at startup rather than by a live repaint |
| `12-webui-light.png` | `helium://settings` in light | `Ctrl+T`, typed the URL, 7 s settle, captured the same window |
| `13-webui-dark.png` | `helium://settings` in dark | same page, dark session |
| `14-tabstrip-ab.png` | top 132 px of two runs of the same page at the same geometry: `XDG_CURRENT_DESKTOP=GNOME` (top) and `=Cutefish` (bottom), 200 % zoom — **taken from the previous binaries, so its Cutefish half shows Chromium's trailing-edge buttons** | two launches, `import -window`, crop, `-append` with a label band |

What the re-shot images prove, measured rather than asserted (all coordinates are
window-relative pixels, all colours read with `convert -format "%[pixel:p{x,y}]"`):

- The caption buttons are at the **leading** edge in all four. In the 170x62 px corner
  region, `compare -metric AE` against the previous images gives 6815 / 6675 / 6852 /
  6711 differing pixels — two thirds of that corner — while the whole-window
  difference is 102 k–136 k of 1,474,560 px (7–9 %), the rest being favicons and
  network spinners.
- There is an outer frame band: along y=600 the first three pixels are `#C4C5C8`
  (light) / `#181819` (dark), x=3 is the rounded edge transition
  (`#B8B9BC` / `#343434`), and from x=4 the window body begins
  (`#EEEEEE` / `#222222`). The same three-pixel band runs along the top (y=0…2).
- **What is wrong in them:** the strip the plates sit in, and the window's own corner
  pixels, are black. Sampling between the buttons gives `#141415` at (50,25) in the
  light capture and `#060606` at (50,10) in the dark one, and (0,0) through (6,6) are
  `srgb(0,0,0)` in both — where the reference (the toolkit's own window, the image this
  edition is built to match) shows the caption strip in the titlebar colour `#1C1C1D`
  with the plates slightly lighter at `#272728`. `BrowserFrameViewLinux::OnPaint` draws
  that area from `frame_background()`, which nothing fills in on the fallback ui, so the
  caption colour never arrives; the plates themselves are painted over the black by
  `cutefish_nav_button_provider`, which is why they read correctly in light mode and
  nearly vanish in dark. This is a real gap in the ninth patch, not a capture artefact:
  the plate geometry and the leading-edge order are right, the surface behind them is
  not. It needs a tenth overlay patch (a caption background from the Cutefish palette)
  and therefore another build. See `docs/LIMITATIONS.md`.

Environment: Ubuntu 22.04 sandbox, `Xvfb :97 -screen 0 1600x1000x24 -dpi 96`,
`openbox` as the window manager, a private `dbus-daemon` session bus, and
`tools/cutefish/cf_appearance.py` — a stand-in for `cutefish-services` that serves
`org.cutefish.Services` / `/org/cutefish/Services/Appearance` with the four
properties `//ui/cutefish/cutefish_settings.cc` reads (`isDarkMode`,
`accentColor`, `continuousCorners`, `coloredWindowControls`) and a `Refresh()`
method that re-reads a JSON file and emits `PropertiesChanged`.

Reproduce with `tools/cutefish/render_session.sh` (`up`, `run`, `set`, `shot`,
`down`). The bundle used was the `*_linux.tar.xz` release asset unpacked to
`/tmp/bundle/` (this pass: `/tmp/bundle-b2/`, 412 MB unpacked, 332 tar entries); the
AppImage was verified separately with `APPIMAGE_EXTRACT_AND_RUN=1`.

The committed script was re-run after these images were shipped, to check that it
reproduces them: `run Cutefish` + `set isDarkMode=false` + `shot` gave a window
of the same geometry (1536x960), the same mean brightness (234.541) and
**184 differing pixels out of 1,474,560** against the *then-current*
`10-window-light.png` (`compare -metric AE`) — the residue is favicon/network
spinners, not layout. That check was made against the previous binaries; the images
now in this directory are the re-shot ones.

### Why openbox and not bare Xvfb

Chromium decides between server-side and client-side decorations from
`prefs::kUseCustomChromeFrame`, whose default comes from
`ui::GetCustomFramePrefDefault()` (`ui/base/x/x11_util.cc:371`): true only when
the WM advertises `_NET_WM_MOVERESIZE` and is not a known tiling WM. On an
unknown WM the default is false, and with no WM at all even stock Chromium draws
no caption buttons — a control run of the sandbox's own `/usr/bin/chromium`
behaved the same way. So the frames in 10–13 are Chromium's custom frame with
this edition's theme, which is what a Cutefish Wayland session would show
(`ui/ozone/platform/wayland/ozone_platform_wayland.cc:351` sets the same default
to true unconditionally). They are **not** a screenshot of the Cutefish
compositor's own decorations, which no build here has ever met.

### What was measured, not assumed

- The browser really does talk to the bus: with `XDG_CURRENT_DESKTOP=Cutefish`
  it issues `NameHasOwner`, `GetNameOwner` and then
  `org.freedesktop.DBus.Properties.GetAll` on `org.cutefish.Services`
  (`dbus-monitor`, captured during the session).
- No `libgtk*` and no `libqt*` appear in `/proc/<pid>/maps` for the running
  process, so the frames above are painted by the fallback/Cutefish Linux UI,
  not by a GTK theme.
- Mean window brightness: 234 (light, `10`) vs 37 (dark, `11`); 250 vs 36 on the
  settings page (`12` vs `13`).
- The GNOME/Cutefish tab-strip crops in `14` differ in 127,729 pixels
  (`compare -metric AE`), i.e. the difference is the render, not the caption text.
- Isolated profile confirmed at runtime: the crashpad helper runs with
  `--database=/root/.config/helium-cutefish/Crash Reports`.

### Caveats that belong with these images

1. **Live repaint is only partly proven.** Flipping `isDarkMode` while the
   browser was running repainted the window in two captures (1,474,300 pixels
   changed) but did not repaint in three of four later flips. The
   `PropertiesChanged` → `NativeTheme::NotifyOnThemeChanged` path therefore works
   at least once per session with the stand-in service; it is not reliably
   reproducible without the real `cutefish-services`, and the images above use
   startup state, which does work every time.
2. **Caption controls are Chromium's, not ours.** `10`–`13` show
   `ViewsNavButtonProvider` art at the trailing edge, and the window has no
   rounded corners or drop shadow. `CreateOpaqueBrowserFrameViewLinux` in
   `chrome/browser/ui/views/frame/browser_frame_view_factory_views.cc` only asks
   `LinuxUiTheme` for a nav-button provider and a frame provider when
   `theme_service_factory->UsingSystemTheme()` is true, and
   `ThemeServiceAuraLinux::UsingSystemTheme()`
   (`chrome/browser/themes/theme_service_aura_linux.cc:153`) returns true only
   when a `SystemThemeLinux` supplier (`ThemeType::kNativeX11`, i.e. GTK or Qt)
   is installed. The Cutefish theme is the fallback UI with a null supplier, so
   that gate never opens on a Cutefish session. `linux/native-frame-theme.patch`
   widens it, but it is not in the binary these images came from — so the caption
   row in `10`–`13` is the released behaviour, not the intended one. See
   `LIMITATIONS.md` item 17.
3. **Scale.** `--window-size=1280x800` renders as 1536x960 in these crops because
   the sandbox screen is 1600x1000 at a 1.2 device scale; the 200 % zoom in `14`
   is a crop-and-scale of the same window, applied equally to both halves.
4. **Fonts and icons** are Helium's, not Cutefish's — the edition reads the
   toolkit's 9 pt metric into the palette but does not override Chromium's font
   defaults, and the Cutefish icon theme is not installed as the browser's icon
   theme (`LIMITATIONS.md` 11, 12).

## 2. Earlier reference images (01–04)

`01-stock-helium.png` and `02-dark-mode.png` are the **upstream** Helium 0.23.4.1
binary (not this fork) run on the same kind of headless session, kept as the
"what it has to match" baseline. `03-webui-tokens-before/after.png` and
`04-webui-tokens-*.png` are not renders of the patch at all: they are the stock
runtime with `patches/cutefish/ui/webui-tokens.patch`'s declarations pushed in
over CDP by `tools/cdp_webui_demo.py`, because no patched binary existed when
they were made. `docs/TESTING.md` §5 describes that method. They are superseded
by `12`/`13`, which come from the real build.

## 3. The card built from them (`docs/images/social-preview.png`)

`tools/cutefish/make_social_preview.sh` composites `docs/images/social-preview.png`
(1280x640, 177,422 B as of the 2026-12-24 re-render; the previous build's card was
177,776 B) out of three of the renders above. It is not a screenshot: it
is a layout — `11-window-dark.png` scaled to 500x312 at +740+40,
`10-window-light.png` scaled to 384x240 at +48+380, `14-tabstrip-ab.png` scaled to
640x128 at +460+460, three 1 px `#3a3a42` outlines behind them, and four lines of
DejaVu text on `#17171a`. Nothing is drawn to look like browser UI that is not in a
capture, and no pixel comes from an image generator.

The version and engine strings are read from the tree rather than typed in —
`helium-chromium/version.txt`, `chromium_version.txt`, `revision.txt` and
`revision.txt` through the same mapping `utils/helium_version.py` uses
(`MINOR = chromium_major - 136`), so the card cannot quietly claim a version that
was never built. Re-run the script after every screenshot refresh; it fails rather
than guessing if any of the three captures is missing.

GitHub has no endpoint for this image on a repository token — `GET
/repos/…/social-preview` and `/social_preview` both 404, and GraphQL's `Repository`
has no social-preview field in its schema or among the mutations — so it is only
the committed asset and the copy attached to the release. Making it the actual
repository card is a click in **Settings → General → Social preview**, which needs
the logged-in web UI.
