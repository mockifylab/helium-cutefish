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
3. **GN graph unvalidated.** No `gn` binary ships in the tarball
   (`buildtools/linux64/` is absent), so `gn gen --fail-on-unused-args`,
   visibility edges and the `//ui/cutefish` dependency cycle question were checked
   by reading `ui/linux/BUILD.gn` (the patch adds the dep to `:linux_ui_factory`,
   which already deps `//ui/views`; `//ui/cutefish` deps `//ui/linux:linux_ui`, so
   there is no cycle) rather than by the tool.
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
7. **No continuous tab-strip track.** Cutefish's `window_tab_bar.cpp` draws one
   pill track behind all tabs; `TabStrip` exposes no paint hook that a patch can
   reach without restructuring it, so the edition gives each tab a capsule plate
   with the right radii and colours instead. Visually close, structurally different.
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

13. **Profile is shared with Helium.** `data_dir_basename` in
    `chrome/common/chrome_paths_linux.cc` is `net.imput.helium`, so both editions
    use `~/.config/net.imput.helium` and Chromium's single-instance handoff means
    only one runs at a time. `HELIUM_CONFIG_HOME` (same function) separates them;
    the packaging does not set it by default, deliberately.
14. **`com.cutefish.helium` is a placeholder reverse-DNS id** — not owned by imput,
    not owned by the Cutefish OS project. Change it before publishing AppStream
    metadata. The metainfo also has no screenshots and a `helium@localhost`
    maintainer address, so `appstreamcli validate` (not installed here) would
    report findings.
15. **`StartupWMClass=Helium`** is what the engine actually reports (measured with
    `xprop`), so a window manager may group the edition with upstream Helium.
    Fixing that means changing branding, which would fork Helium's own identity.

## Artwork

16. **The application icon is AI-generated raster.** The scalable hicolor entry is
    the 512 px PNG embedded in an SVG, not a redrawn vector; the chroma-key
    step (`make_icons.py`) leaves a 1 px eroded edge, and at 16 px the fish is
    legible but soft. A hand-made SVG from the toolkit's icon grid would be better.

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
22. No CI workflow added for the fork; upstream's `build-steps.yml` would run it
    unchanged once the branch is pushed to a repo with runners.
