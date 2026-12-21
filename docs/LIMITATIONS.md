# Remaining limitations

Honest list. Grouped by what stops them, because "not done" and "not provable
here" are different problems.

## Blocking: the build

1. **No binary exists.** This sandbox has 4 cores, 7.5 GiB RAM, no swap and 16 GiB
   free disk; the extracted Chromium tree alone is 11 GiB and upstream's CI needs
   ten chained 5-hour ninja jobs per arch. `docs/BUILDING.md` is the reproducible
   hand-off. Everything below follows from this.
2. **The Cutefish interface has never been rendered.** The frame provider, caption
   buttons, tab pills, colour mixer and metrics are verified to apply, to be
   mounted, and to compile-check against the real 159 headers — not to paint.
3. **GN graph audited with the pinned `gn`, not with the Chromium sysroot.**
   The exact `gn` pinned by Chromium 159's DEPS
   (`git_revision:4df39f484f1f49f5c7f6264adc88d27811cb7b00`, version 2616) was
   fetched from CIPD outside the repo and run against the patched tree:
   `gn gen --fail-on-unused-args` succeeds (37,058 targets from 5,103 files) and
   `gn check` reports `Header dependency check OK` for `//ui/cutefish:*`,
   `//ui/linux:*`, `//chrome/common:*` and `//chrome/browser/ui/color:*`
   (`docs/logs/gn-audit.log`). Two things were synthesised in this sandbox to
   let that run — `build/config/gclient_args.gni` and the rust/llvm version
   stamps, plus `use_sysroot=false` because the sysroot is not downloaded — and
   those files live only in the throwaway tree, not in the repo, so the CI run
   remains the authoritative `gn gen`. `gn check` on
   `//chrome/browser/ui/tabs:*` reports four errors in upstream Helium files
   (`pinned_tab_codec.cc`, `tab_strip_model.cc`), none mentioning cutefish and
   none new; `gn check` is not part of the CI build. `enable_nacl=false` is
   **not** set anywhere: NaCl was removed from Chromium and
   `gn gen --fail-on-unused-args` fails with `The variable "enable_nacl" was set
   as a build argument but never appeared in a declare_args() block`.
4. **No packaging artefact.** `.deb`, `.rpm` and `.AppImage` recipes are written and
   shell-checked, but `debbuild`, `rpmbuild` and `appimagetool` are not installed
   and there is no `out/Default` to package.
5. **No `views_tests` / `browser_tests` / pixel tests.**

## Design gaps in what is implemented

6. **No compositor blur.** Chromium has no client for the Cutefish compositor's
   blur, and the tree contains neither an `org.cutefish.Compositor` D-Bus blur
   method nor a `ext_background_effect` protocol
   (`grep -rn "cutefish_surface_blur\|ext_background_effect" build/src` finds
   nothing). The frosted look is therefore a flat translucent tint.
7. **The tab-strip track is painted but has never been seen.** Cutefish's
   `window_tab_bar.cpp` draws one pill track behind all tabs; the edition now
   does the same from `TabStrip::OnPaint()`
   (`patches/cutefish/ui/tab-strip.patch`, inside `#if BUILDFLAG(IS_LINUX)` and
   behind `cutefish::IsCutefishDesktop()`, using
   `palette.window_tab_bar_track`), and the inactive tab fill was made
   transparent in `cutefish_chrome_color_mixer.cc` so the track shows through
   the unselected tabs. The geometry (tab bounds inset by `kTabStripPadding` /
   `kTabstripToolbarOverlap`) and the API calls compile-check through
   `tools/cutefish/tab_strip_onpaint_probe.cc`, but there is no binary here to
   render it.
8. **Bottom window corners are not mask-clipped.** Only the top radii are ours;
   the bottom corners rely on the shell. On a compositor that does not round
   client corners, a CSD window shows square bottom corners.
9. **Toolkit tokens we do not use.** `theme.h` declares `bigRadius` (12) and
   `hugeRadius` (14), but no widget in the checked-out toolkit consumes them
   (verified by grep), so they are not mapped onto Chromium shape tokens; mapping
   them would be guessing at intent.
10. **WebUI coverage is token-level.** The patch changes five `.css` files
    (`cr_button`, `cr_dialog`, `cr_shared_vars`, `cr_toast`,
    `cr_toolbar_search_field`). WebUI *colours* follow automatically because they
    come from the colour provider, but per-page accents, the New Tab Page's own
    styling and font choices are not touched — the toolkit's 9 pt font is not
    forced onto WebUI pages.
11. **Fonts are not switched.** The toolkit uses 9 pt (`fontSize()` = pt × 4 / 3);
    the edition reads it into the palette but does not override Chromium's font
    defaults, so UI text keeps Helium's font at Helium's sizes.
12. **Icon theme is not integrated.** Cutefish icons
    (`/data/work/cutefish/icons`) are not used as the browser's icon theme; only
    the application icon is ours.

## Identity and coexistence

13. **Isolated profile is gated on the Cutefish desktop.** On a Cutefish session
    `GetDefaultUserDataDirectory()` in `chrome/common/chrome_paths_linux.cc` now
    uses `helium-cutefish` as the basename (`patches/cutefish/linux/profile-directory.patch`),
    so the profile is `~/.config/helium-cutefish` and the edition no longer
    shares `net.imput.helium` with stock Helium (no shared bookmarks, extensions
    or singleton socket). On other desktops the basename stays `net.imput.helium`
    so upstream behaviour is unchanged. `HELIUM_CONFIG_HOME` still overrides the
    config directory and `--user-data-dir` overrides everything. The new path
    has not been exercised at runtime because there is no build; the gate is the
    same `cutefish::IsCutefishDesktop()` already covered by the syntax check.
14. **`com.cutefish.helium` is a placeholder reverse-DNS id** — not owned by imput,
    not owned by the Cutefish OS project. Change it before publishing AppStream
    metadata. The metainfo also has no screenshots and a `helium@localhost`
    maintainer address, so `appstreamcli validate` (not installed here) would
    report findings.
15. **`StartupWMClass=Helium`** is what the engine actually reports (measured with
    `xprop`), so a window manager may group the edition with upstream Helium.
    Fixing that means changing branding, which would fork Helium's own identity.

## Artwork

16. **The application icon is hand-written vector, not a designer's drawing.**
    The scalable hicolor entry is now a pure-vector 5.4 KB SVG on the toolkit's
    64-unit plate (`cutefish-application-plate.svg`, panel 4..60, continuous
    corners) with gradients and flat fish/balloon/fin shapes;
    `make_icons.py` rasterises it with `rsvg-convert` into the ten PNG sizes and
    all ten were checked for dimensions and legibility (16 px is legible). The
    old AI raster master is kept in `source/` for reference only. It has not
    been reviewed by a Cutefish designer.

## Untested because there is no Cutefish session

17. The D-Bus path (`CutefishSettings::StartWatching`, `PropertiesChanged`,
    `GetAll`) has never talked to a live `org.cutefish.Services`; the interface
    names, property names and design tokens were read out of
    `cutefish-toolkit/src/ui/appearance.cpp`, `theme.h`, `button.cpp`, `menu.cpp`,
    `window.cpp`, `window_tab_bar.cpp`, `scroll_bar.cpp`, `combo_box.cpp`,
    `text_field.cpp`, `dialog_window.cpp`, `toolkit_colors.cpp` and `geometry.cpp`.
18. HiDPI scaling (`ScaleValue()`) and the dark-mode ramps are computed from the
    toolkit's HSV-value model but not compared against a rendered Cutefish widget.
19. Wayland vs X11 behaviour of the frame provider, and interaction with the
    Cutefish compositor's own decorations, are unverified.

## Deliberately not done

20. No Chromium rewrite, no WebView, no second architecture, no extension-based
    theming — per the brief.
21. No changes to privacy, networking, extensions, uBlock, DRM or the updater: the
    edition is interface-only, so upstream's security posture and
    `package/README.md` rules (no `--no-sandbox`, no `is_cfi=false`) still hold.
22. The GitHub Actions workflow (`.github/workflows/build-cutefish.yml` +
    `build-cutefish-steps.yml`, `.github/actions/submodule-cutefish`,
    `.github/actions/package-cutefish`, `package/cutefish/docker-package-cutefish.sh`)
    has not run on GitHub here: it is validated as YAML and with actionlint
    1.7.7 (exit 0), and its shell with `bash -n`. Its first real run is the first
    full build. It expects both forks under the same GitHub owner, checks out
    `https://github.com/<owner>/helium.git` for the submodule, and needs no GPG
    secrets (packages are unsigned).
