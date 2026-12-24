# The Cutefish UI implementation

How the edition is put together, what each piece touches, and how it stays
isolated from upstream. Design decisions and the approach comparison are in
`docs/ARCHITECTURE.md`; this file is the reference for the code.

## Layout

```
helium-chromium/chromium/                     whole files, mounted by utils/mount.py
├── ui/cutefish/                            the toolkit bridge, //ui/cutefish
│   ├── BUILD.gn
│   ├── cutefish_desktop.{h,cc}             IsCutefishDesktop(), //ui/cutefish:desktop
│   ├── cutefish_palette.{h,cc}             design tokens, colour ramps
│   ├── cutefish_settings.{h,cc}            desktop appearance state + D-Bus
│   ├── cutefish_glyphs.{h,cc}              caption glyphs as SkPaths
│   ├── cutefish_nav_button_provider.{h,cc} caption button art
│   └── cutefish_window_frame_provider.{h,cc} frame radii, insets, shadow
├── ui/views/layout/cutefish_metrics.{h,cc} Chromium shape token -> Cutefish radius
└── chrome/browser/ui/color/cutefish_chrome_color_mixer.{h,cc}  colour ids

helium-chromium/patches/cutefish/           9 quilt patches, appended to patches/series
├── linux/desktop-theme.patch
├── linux/window-frame.patch
├── linux/desktop-appearance.patch
├── linux/native-frame-theme.patch
├── ui/chrome-colors.patch
├── ui/layout-metrics.patch
├── ui/tab-strip.patch
├── ui/webui-tokens.patch
└── linux/profile-directory.patch
```

`patches/series` ends with the nine cutefish lines, after every upstream group,
so the edition is applied last and never has to be interleaved with upstream
work. The file carries no comment lines (upstream style: blank lines separate
groups) because `devutils/lint.py` treats every non-blank line as a patch path.

## The pieces

### `//ui/cutefish`

- **`cutefish_desktop`** — `cutefish::IsCutefishDesktop()` alone, in its own
  gn target `//ui/cutefish:desktop` that depends on `//base` only. Every gated
  entry point calls it; `//chrome/common` also reads it to name the profile
  directory and must not pull in the fonts, D-Bus and `//ui/linux` that the rest
  of the theme needs.
- **`cutefish_palette`** — the design tokens, read from the toolkit source rather
  than guessed: radii small 8 / medium 10 / big 12 / huge 14 / window 14
  (`cutefish-toolkit/src/ui/theme.h`), spacings 6 / 9 / 12, font 9 pt converted
  the toolkit's own way (`pt * 4 / 3`). `ScaleValue()` applies the device scale.
  `Color::lighter()` / `darker()` are reproduced as HSV-value ramps because that
  is what `geometry.cpp:89` does — not a fixed alpha blend. Button roles carry
  the toolkit's own ramp: background = alternate background, hover 1.2, press 1.1
  (dark: 1.1 / 1.2), focus ring = highlight at 50 %.
- **`cutefish_settings`** — process-wide appearance state (`SetDarkMode`,
  `SetAccent`, `SetContinuousCorners`, `SetColoredWindowControls`), an observer
  list, `ApplyToNativeTheme()` (which also sets `NativeTheme::set_user_color`, the
  accent source `ui/color/ref_color_mixer.cc` builds its ramps from), and
  `StartWatching()`, a D-Bus client for `org.cutefish.Services` /
  `/org/cutefish/Services/Appearance` / `org.cutefish.Services.Appearance` — the
  names taken from `cutefish-toolkit/src/ui/appearance.cpp:15-17`.
  `cutefish::IsCutefishDesktop()` (in `cutefish_desktop`, above) is the single
  gate: it looks for "cutefish" in `XDG_CURRENT_DESKTOP`, `DESKTOP_SESSION` or
  `XDG_SESSION_DESKTOP`, the same variables `base::nix::GetDesktopEnvironment()`
  reads.
- **`cutefish_glyphs`** — the close / minimise / maximise / restore marks as
  `SkPath`s, drawn by us instead of imitating another desktop's traffic lights.
  The path data is a copy of the toolkit's own
  `data/icons/window-control-{close,minimize,maximize,restore}.svg` (viewBox
  `0 0 14 14`, round caps and joins, stroke `#282828`), including their stroke
  widths: **1.12** for close/minimise/maximise but **1.2** for restore, so
  `WindowGlyphStrokeWidth()` takes the type and not just the size.
- **`cutefish_nav_button_provider`** — `ui::NavButtonProvider`: hit-test sizes,
  hover/press plates (rounded by the toolkit radius), glyph painting, and the
  shadow lobes. The geometry is `window_controls.{h,cpp}`'s, not a guess:
  `kButton 22`, `kSpacing 6`, `kColoredSpacing 1`, `kShadowMargin 5`,
  `kColoredPlate 14`, `kArtwork 14`, `kRim 0.5`, hover/press overlay 0.04 / 0.08,
  plate body weight 1.0 light / 0.25 dark — i.e. a 28 DIP pitch, which is the
  35 px centre-to-centre spacing measured in the toolkit's own window header at a
  1.25 device scale. Chromium 159's `cc::PaintFlags` has no `setMaskFilter`, so the
  soft edge goes through `setImageFilter(sk_make_sp<cc::BlurPaintFilter>(...))`,
  the in-tree replacement (`components/blink/renderer/platform/graphics/filters/fe_gaussian_blur.cc:85`).
- **`cutefish_window_frame_provider`** — `ui::WindowFrameProvider`: the 14 px window
  radius, frame insets and the drop shadow, returned from
  `LinuxUiTheme::GetWindowFrameProvider()`.

### `ui/views/layout/cutefish_metrics`

`GetCutefishCornerRadius(ShapeContextToken)` and
`GetCutefishSysCornerRadius(ShapeSysToken)` map Chromium's shape tokens onto the
toolkit radii (button → medium 10; combobox, textfield, menu aux, badge,
separator → small 8; dialog, menu → window 14; `kFull` stays a capsule). They
return `std::nullopt` for anything the toolkit does not define and immediately
when the desktop is not Cutefish, so Helium's own `GetHeliumCornerRadius()` and
Chromium's defaults still win.

### `chrome/browser/ui/color/cutefish_chrome_color_mixer`

Mixes the ui/system colour ids onto the toolkit palette: `kColorButtonBackground`
(+ `Pressed`), `kColorButtonForeground` (+ `Disabled`), the prominent button
pair, `kColorMenuButtonBackground` (+ `Selected`), `kColorSeparator`,
`kColorSysError`, `kColorSysStateFocusRing`, the overlay-scrollbar set
(`kColorOverlayScrollbarFill`, `FillHovered`, `Stroke`, `StrokeHovered`) and
`kColorCssSystemScrollbar`. Registered in `AddChromeColorMixers()` **after**
`AddHeliumChromeColorMixer()` and **before** `AddNativeChromeColorMixer()`, which
keeps the last word for custom themes.

## What each patch does

| patch | files | effect |
| --- | --- | --- |
| `linux/desktop-theme.patch` | `ui/linux/BUILD.gn`, `ui/linux/linux_ui_factory.cc` | adds `GetCutefishUi()`, which registers the fallback ui *as a theme* so `PortalSettingsLinux` pushes the desktop colour scheme and accent into it; selects it ahead of the GTK/Qt branches so a stale `GTK_THEME` cannot override the desktop; returns it for `SystemTheme::kDefault` on Cutefish instead of `nullptr` |
| `linux/window-frame.patch` | `ui/linux/fallback_linux_ui.cc` | implements `SetColorScheme()` / `SetAccentColor()` (both were empty) behind `IsCutefishDesktop()`; `CreateNavButtonProvider()` returns the Cutefish provider and sets the button order **close, minimise, maximise on the leading edge** (`window_header.cpp` order); `GetWindowFrameProvider()` returns the Cutefish frame provider |
| `linux/desktop-appearance.patch` | `chrome/browser/ui/views/BUILD.gn`, `chrome_browser_main_extra_parts_views_linux.cc` | calls `CutefishSettings::StartWatching()` once the `LinuxUi` instance is set, so appearance changes repaint without a restart |
| `linux/native-frame-theme.patch` | `chrome/browser/ui/views/frame/browser_frame_view_factory_views.cc`, `chrome/browser/ui/views/frame/BUILD.gn` | `CreateOpaqueBrowserFrameViewLinux()` only asks `LinuxUiTheme` for a nav-button provider and a window-frame provider when `ThemeServiceAuraLinux::UsingSystemTheme()` is true, which needs a GTK/Qt `SystemThemeLinux` supplier the fallback ui does not install. Adds `|| cutefish::IsCutefishDesktop()` to that condition, so a Cutefish session actually reaches `BrowserFrameViewLinuxNative` + `BrowserFrameViewLayoutLinuxNative` and the two providers above. Off-Cutefish the extra term is false and the condition is upstream's |
| `ui/chrome-colors.patch` | `chrome/browser/ui/color/BUILD.gn`, `chrome_color_mixers.cc` | compiles the mixer for `is_linux` only and inserts it between the Helium and native mixers |
| `ui/layout-metrics.patch` | `ui/views/BUILD.gn`, `ui/views/layout/layout_provider.cc` | hooks `GetCutefishCornerRadius()` into both `GetCornerRadiusMetric()` overloads, ahead of the Helium hook |
| `ui/tab-strip.patch` | `chrome/browser/ui/tabs/BUILD.gn`, `chrome/browser/ui/tabs/tab_style.cc`, `chrome/browser/ui/views/tabs/BUILD.gn`, `chrome/browser/ui/views/tabs/tab_strip.{h,cc}` | `TabStyle::GetTopCornerRadius()` / `GetBottomCornerRadius()` (both hardcoded `return 8`) now use `CutefishTabPillRadius()`, so tabs follow the toolkit's pill geometry (`window_tab_bar.cpp` draws at `pill.height / 2`); `TabStrip::OnPaint()` paints one pill-shaped `window_tab_bar_track` backdrop behind the row, unioning the visible tabs' bounds inset by `kTabStripPadding` / `kTabstripToolbarOverlap` — the toolkit's one-piece track `Strip::paint` draws |
| `ui/webui-tokens.patch` | `cr_button.css`, `cr_dialog.css`, `cr_shared_vars.css`, `cr_toast.css`, `cr_toolbar_search_field.css` | WebUI radii: button 8 → 10 (mediumRadius), dialog 8 → 14 (windowRadius), card 8 → 14, toast 8 → 10, search field 6 → 8 |
| `linux/profile-directory.patch` | `chrome/common/BUILD.gn`, `chrome/common/chrome_paths_linux.cc` | `GetDefaultUserDataDirectory()` uses `helium-cutefish` as `data_dir_basename` when `IsCutefishDesktop()`, i.e. `~/.config/helium-cutefish`, so the edition has its own profile, extensions and singleton socket; off Cutefish it stays `net.imput.helium`; `HELIUM_CONFIG_HOME` / `--user-data-dir` still win |

## Isolation rules the code follows

1. **Nothing runs off-Cutefish.** Every entry point starts with
   `cutefish::IsCutefishDesktop()` or returns `std::nullopt`; the colour mixer is
   additionally gated by `if (is_linux)` in GN and `#if BUILDFLAG(IS_LINUX)` in the
   registration site.
2. **No macOS-style caption controls.** The glyph set and the leading-edge,
   close-first order come from the toolkit's own `window_header.cpp`.
3. **No hardcoded theme colours where the toolkit has a value.** Radii, spacings
   and ramps are the tokens read out of `cutefish-toolkit`; the fallbacks used
   when D-Bus is silent are the toolkit defaults, documented in
   `cutefish_palette.h`.
4. **Upstream patches are untouched.** The edition is a separate `cutefish/` group
   appended at the end of the series; `devutils/check_patch_files.py` passes.
5. **Whole files over patches where possible.** New code lives in `chromium/`
   (mounted by `utils/mount.py`); the quilt patches only add hook sites.

## Known gaps in the interface

See `docs/LIMITATIONS.md`. The ones that matter for what you can see:

- **The two providers in `fallback_linux_ui.cc` were never consulted, and are
  fixed in source.** `CreateNavButtonProvider()` and `GetWindowFrameProvider()`
  returned the Cutefish objects, yet `docs/screenshots/10`–`13` still show
  Chromium's `ViewsNavButtonProvider` and a square frame, because
  `CreateOpaqueBrowserFrameViewLinux()` only asks for them when
  `ThemeServiceAuraLinux::UsingSystemTheme()` is true — which requires a GTK/Qt
  `SystemThemeLinux` supplier that the fallback UI does not install.
  `linux/native-frame-theme.patch` widens that condition for
  `cutefish::IsCutefishDesktop()`. It passes the series validation, the devutils
  gate and the syntax check, but the released binaries predate it, so the
  screenshots above are still the unfixed look until the next build.
  `LIMITATIONS.md` 17.
- The tab-strip track and the pill radii **do** render
  (`docs/screenshots/14-tabstrip-ab.png`, same binary under
  `XDG_CURRENT_DESKTOP=GNOME` vs `=Cutefish`, 127,729 differing pixels), as does
  the colour mixer on WebUI pages (`12`, `13`).
- The isolated `~/.config/helium-cutefish` profile is confirmed at runtime from
  the released binary's crashpad `--database` argument.
- Live dark-mode repaint through D-Bus `PropertiesChanged` was observed twice and
  failed to repeat in three of four later flips with the stand-in service;
  startup state works every time. Not yet diagnosed against real
  `cutefish-services`.
- Chromium cannot ask the Cutefish compositor for blur (no
  `cutefish_surface_blur` / `ext_background_effect` protocol in the tree), so the
  frosted look is a flat translucent tint.
