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
├── chrome/browser/ui/color/cutefish_chrome_color_mixer.{h,cc}  colour ids
└── chrome/browser/ui/views/toolbar/cutefish_toolbar_plate.{h,cc}  top-bar button plates

helium-chromium/patches/cutefish/           13 quilt patches, appended to patches/series
├── linux/desktop-theme.patch
├── linux/window-frame.patch
├── linux/desktop-appearance.patch
├── linux/native-frame-theme.patch
├── linux/profile-directory.patch
├── ui/chrome-colors.patch
├── ui/layout-metrics.patch
├── ui/tab-strip.patch
├── ui/toolbar-plates.patch
├── ui/top-bar-geometry.patch
├── ui/webui-tokens.patch
├── core/edition-version.patch
└── core/low-memory-defaults.patch
```

`patches/series` ends with the thirteen cutefish lines, after every upstream group,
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
  `GetInterNavButtonSpacing()` is the pitch's other half and for a plate it is a
  subtraction, not `kSpacing`: Chromium applies that value *between the images*,
  while the toolkit's 6 DIPs (the spec's 8) are between the visible controls, and
  each plate image already carries `kControlShadowMargin` of transparent band on
  both sides for the shadow. Returning `kControlSpacing - 2 * kControlShadowMargin`
  (= -2, so the images overlap by 2 DIPs of padding nobody can see) leaves the
  discs 8 DIPs apart inside 30 DIP hit targets — the 28 DIP pitch above. The band
  is a constructor argument of `ControlImageSource` rather than the
  `kControlShadowMargin` constant because the coloured-dot mode needs none: a dot
  is drawn flat, its image is the 20 DIP control box, the leading inset lands the
  dot itself at `kControlBrowserMargin`, and no correction applies. Dots then sit
  7 DIPs apart against the spec's 1; closing that last 6 would overlap the images
  by 5 DIPs and hand the edge of one dot's hit box to its neighbour, which is the
  kind of thing not to change without a build to look at.
- **`cutefish_window_frame_provider`** — `ui::WindowFrameProvider`: the 14 px window
  radius, frame insets and the drop shadow, returned from
  `LinuxUiTheme::GetWindowFrameProvider()`.
  `IsTopFrameTranslucent()` answers `false`. That answer is not a hint: it becomes
  `BrowserFrameViewLinuxNative::GetTranslucentTopAreaHeight()`, which
  `desktop_window_tree_host_linux.cc` and `browser_desktop_window_tree_host_linux.cc`
  subtract from the argument to `SetOpaqueRegion()`. Answering `!solid_frame_` — as
  the class used to — declared the whole 44 DIP bar non-opaque, which is what left
  the band behind the caption buttons unpainted on a session with no compositor.
  `WindowFrameProviderGtk` answers the same question as
  `!solid_frame_ && HeaderIsTranslucent(type_)`, i.e. `false` for an opaque theme; the
  soft corners never depended on it, they come from `GetTopCornerRadiusDip()`.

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

Every colour it sets is opaque. The toolkit builds its surfaces by laying a
translucent colour on the window — a tab track that is black at 4.5 %, a raised
pill that is white at 80 % — because its window is itself translucent over the
desktop's blurred backdrop, and this edition cannot ask for that blur. So each
layer is flattened onto the layer under it with `cutefish::BlendOver()` (a
Porter-Duff source-over in `cutefish_palette.cc`) at the point the colour id is
defined: `rail = BlendOver(window_tab_bar_track, frame)`,
`raised = BlendOver(window_tab_bar_selected, rail)`,
`hover = BlendOver(item_pressed, rail)`. Over the horizontal strip that is exactly
the pixel `TabStrip::OnPaint()` used to compose, so nothing there changes; what it
fixes is the vertical strip, which paints no track behind its row the way
`TabStrip::OnPaint()` does.
`VerticalTabStripRegionView` gives its surface a `CustomCornersBackground` built
from `FrameTheme()` and `ToolbarTheme()` (`vertical_tab_strip_region_view.cc:202`),
and `FrameTheme` resolves to `ui::kColorFrame{Active,Inactive}` — so before
`kColorTabBackgroundInactiveFrame*` were flattened to the rail, an unchosen
vertical tab was `SkColorSetA(track, 0)`, fully transparent, and showed the window
behind it instead of the strip. `GetLayoutConstant(kVerticalTabCornerRadius)` is
already 8, so the pills keep the toolkit's radius without a patch.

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
| `ui/toolbar-plates.patch` | `chrome/browser/ui/views/BUILD.gn`, `chrome/browser/ui/views/toolbar/toolbar_button.cc` | `ToolbarButton::UpdateColorsAndInsets()` installs `cutefish::CreateToolbarPlateBackground()` instead of the default painter when `IsCutefishDesktop()`, so every top-bar control gets the same flat opaque plate the caption buttons have, with the same hover and pressed fills. Off Cutefish the original `default_background_color_id_` path runs unchanged |
| `ui/top-bar-geometry.patch` | `chrome/browser/ui/BUILD.gn`, `chrome/browser/ui/layout_constants.cc`, `chrome/browser/ui/views/toolbar/BUILD.gn`, `chrome/browser/ui/views/toolbar/toolbar_view.cc` | `TOOLBAR_INTERIOR_MARGIN` grows vertically to `(44 - kLocationBarHeight) / 2`, which makes the unified bar 44 px with the pill in the middle; `GetCenteredLocationBarBounds()` caps the centred pill at 540 px and holds it at 280 px while the slot is that wide |
| `core/edition-version.patch` | `base/version_info/version_info_values.h.version` | adds `HELIUM_PRODUCT_VERSION`, expanded from `platform_tree/version.txt` by `utils/helium_version.py`, so the edition's number (1.2.1) is what `--version` and the about page report while the four `chrome/VERSION` keys stay the derived ones |
| `core/low-memory-defaults.patch` | `components/performance_manager/public/user_tuning/prefs.h`, `chrome/browser/chrome_content_browser_client.{h,cc}` | memory-saver discard delay 120 → 15 min; `prefs::kDiskCacheSize` default 0 → 104857600; `GetMaxRendererProcessCountOverride()` returns 8 up to 8 GiB and 14 up to 16 GiB, and 0 above that so Chromium's own table still applies |

## Isolation rules the code follows

1. **Nothing runs off-Cutefish.** Every entry point starts with
   `cutefish::IsCutefishDesktop()` or returns `std::nullopt`; the colour mixer is
   additionally gated by `if (is_linux)` in GN and `#if BUILDFLAG(IS_LINUX)` in the
   registration site.
2. **No macOS-style caption controls.** The glyph set and the leading-edge,
   close-first order come from the toolkit's own `window_header.cpp`.
3. **Two authorities, named.** Geometry and the caption-button art are the
   toolkit's own, read out of `cutefish-toolkit` and recorded in
   `cutefish_palette.h`; the frame and the frosted look follow them. The flat
   surfaces of the unified top bar - the bar's fill, the separator, the pill,
   the plate fills and their hover and pressed states, the accent green - are the
   numbers the edition's UI spec gives, because the toolkit has no equivalent for
   a browser toolbar and `kColorToolbar` has to resolve to something opaque. The
   header of `cutefish_palette.h` says which constant came from which authority.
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
- Chromium cannot ask a compositor for blur: no `cutefish-surface-blur-v1` exists in
  the tree and the `ext-background-effect-v1` protocol that
  `third_party/wayland-protocols` ships is bound by nothing in `ui/ozone`, so the
  frosted look is a flat translucent tint.
- **The right-hand favicon rail is not implemented.** The UI spec asks for the
  horizontal tab strip to be switched off and replaced by a 42 px vertical rail
  of 28 px favicons with a green ring on the active one. `BrowserView` already
  owns a `VerticalTabStripRegionView` (`browser_view.cc:1113`) with collapsed and
  hover-expanded states, and `layout_constants.h` already declares
  `GetVerticalTabStripCollapsedWidth()`, `kVerticalTabHeight` and
  `kVerticalTabStripCollapsedVerticalPadding` - so the feature to reshape is
  there, but forcing it on, sizing it to 42 px and hiding the horizontal strip is
  a layout change across `BrowserView` and `TabStripRegionView`, not a style
  tweak. It needs the build-and-look loop, so it is deliberately not attempted
  blind in a branch that cannot compile locally.
- **Two of the spec's D-Bus names do not exist.** The spec says to watch
  `org.cutefish.Settings` at `/Theme`, and `~/.config/cutefishos/theme.conf`.
  Neither is real: `cutefish-toolkit/src/ui/appearance.cpp:15-17` and
  `xdg-desktop-portal-cutefish/src/settingsportal.cpp:19-21` both use the service
  `org.cutefish.Services`, the path `/org/cutefish/Services/Appearance` and the
  interface `org.cutefish.Services.Appearance`, and there is no `theme.conf`
  anywhere in the toolkit, services or compositor sources - the dark-mode flag is
  D-Bus state, not a file. The edition watches the real names, so the file watcher
  was not added; adding one for a path that is never written would be dead code.
- **Several of the low-RAM items were already true**, and were checked rather
  than re-stated: high-efficiency mode is on by default in Helium
  (`patches/helium/core/memory-saving-by-default.patch`),
  `kProcessPerSiteUpToMainFrameThreshold` is `FEATURE_ENABLED_BY_DEFAULT` off
  Android (`content/public/common/content_features.cc:1094`),
  `kBackgroundModeEnabled` already registers false
  (`background_mode_manager.cc:361`), `use_vaapi` is already on for Linux
  x86/x64/arm64 under X11 or Wayland (`media/gpu/args.gn:16`) and ANGLE is the
  only GL path (`ui/gl/features.gn`). `--media-cache-size` does not exist in this
  Chromium - no declaration in `chrome/common/chrome_switches.h` and no reader -
  so it is not passed. `--disk-cache-size` does exist and maps to
  `prefs::kDiskCacheSize` (`chrome_command_line_pref_store.cc:104`); the edition
  sets the pref default instead of the switch, so the cap applies without the
  flag showing up in `about:version`.
