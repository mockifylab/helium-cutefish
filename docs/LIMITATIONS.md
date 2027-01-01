# Remaining limitations

Honest list. Grouped by what stops them, because "not done", "not provable
here" and "done but not visible" are different problems.

Updated for the 0.23.4.1-cutefish build, which is the first build that exists:
items 1, 2, 4, 7, 13, 18 and 23 were written when there was only a source tree
and are now restated against a real binary; item 17 was new and now carries a
source fix that has not been built yet.

## Status of the build

1. **The build works, on x86_64 only.** Run
   [51081536899](https://github.com/mockifylab/helium-cutefish/actions/runs/51081536899)
   completed the `resolve → prep → build_part_01…03 → package` chain on
   GitHub-hosted runners and produced the AppImage, .deb and tarball released as
   `0.23.4.1-cutefish`. `arm64` has never been built: the workflow supports it
   (`arch: arm64` or `both`), but the 0.23.4.1 release ran one arch. Locally the
   toolchain still cannot run here (4 cores, 7.5 GiB RAM, no swap), so all
   runtime evidence below comes from the released binaries, not from a local
   build.
2. **The interface renders, and the released captures still carry two defects.** See
   `docs/RENDERING.md` for the five captures and their provenance. The tab-strip
   track, the pill radii, the colour mixer, the WebUI tokens, the dark/light switch,
   the leading-edge caption plates and the rounded client-side frame are all visible
   in them. What those captures show wrong is the band behind the caption plates
   painting black (25) and the vertical tab strip's transparent colours (26); both
   are fixed in source on `cutefish-edition` and neither is in a released binary.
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
4. **Packaging: three formats built and verified, two not built.** The AppImage,
   .deb and tarball shipped in the release; `unzip -t` on every artefact zip,
   `dpkg-deb -I` on the .deb, `unsquashfs -s` on the AppImage
   ("Found a valid SQUASHFS 4:0 superblock", zstd, 131072, 345 inodes), and
   `--version` executed from the AppImage. `.rpm` was **not** built —
   `rpmbuild` is not installed here and the pipeline does not produce it, even
   though `package/cutefish/helium-cutefish-bin.spec` is written to serve both.
   Nothing is signed: no `.asc`, no `.zsync`, no GPG key, so
   `appstreamcli validate` and signature checks are not part of the evidence.
5. **No `views_tests` / `browser_tests` / pixel tests.** None were run, locally or
   in CI. The interface evidence is screenshots and D-Bus traces, not tests.

## Design gaps in what is implemented

6. **No compositor blur.** Chromium has no client for a compositor blur. There is no
   `org.cutefish.Compositor` D-Bus method and no `cutefish-surface-blur-v1` anywhere
   in the tree. `third_party/wayland-protocols` does carry the
   `ext-background-effect-v1` XML behind an `ext_background_effect_protocol` target
   (`BUILD.gn:38`), but nothing binds it: a tree-wide grep of the `.cc` and `.h`
   files for `ext_background_effect` is empty, and so is a grep of `ui/ozone` for
   `background.effect`. Binding it would be a Wayland-only client and this edition
   runs its frame code on X11 too, so the frosted look stays a flat translucent tint.
7. **The tab-strip track is now visible, and only partly right.**
   `14-tabstrip-ab.png` shows it: one pill-shaped track behind the whole row,
   from `TabStrip::OnPaint()`
   (`patches/cutefish/ui/tab-strip.patch`, inside `#if BUILDFLAG(IS_LINUX)` and
   behind `cutefish::IsCutefishDesktop()`, using
   `palette.window_tab_bar_track`), with the inactive tab fill now flattened to that
   same track colour laid over the bar (`cutefish::BlendOver()` in
   `cutefish_chrome_color_mixer.cc`) so the vertical strip — which paints no track
   behind its row — gets an opaque tab instead of a transparent one; see 26. What is not
   verified is the geometry against the real toolkit: the inset uses
   `kTabStripPadding` / `kTabstripToolbarOverlap`, which are Chromium's numbers,
   not `window_tab_bar.cpp`'s, and no Cutefish widget has been rendered next to
   it for comparison.
8. **Bottom window corners are not mask-clipped.** Only the top radii are ours;
   the bottom corners rely on the shell. On a compositor that does not round
   client corners, a CSD window shows square bottom corners. Moot until item 17
   is fixed, because the frame provider is not being consulted at all.
9. **Toolkit tokens we do not use.** `theme.h` declares `bigRadius` (12) and
   `hugeRadius` (14), but no widget in the checked-out toolkit consumes them
   (verified by grep), so they are not mapped onto Chromium shape tokens; mapping
   them would be guessing at intent.
10. **WebUI coverage is token-level.** The patch changes five `.css` files
    (`cr_button`, `cr_dialog`, `cr_shared_vars`, `cr_toast`,
    `cr_toolbar_search_field`). WebUI *colours* follow automatically because they
    come from the colour provider, but per-page accents, the New Tab Page's own
    styling and font choices are not touched — the toolkit's 9 pt font is not
    forced onto WebUI pages. `12-webui-light.png` / `13-webui-dark.png` show the
    result: the corners and the follow-the-theme colours are there, the page
    layout is Helium's.
11. **Fonts are not switched.** The toolkit uses 9 pt (`fontSize()` = pt × 4 / 3);
    the edition reads it into the palette but does not override Chromium's font
    defaults, so UI text keeps Helium's font at Helium's sizes. Visible in every
    screenshot.
12. **Icon theme is not integrated.** Cutefish icons
    (`/data/work/cutefish/icons`) are not used as the browser's icon theme; only
    the application icon is ours.

## Identity and coexistence

13. **Isolated profile: implemented and confirmed at runtime.** On a Cutefish
    session `GetDefaultUserDataDirectory()` in `chrome/common/chrome_paths_linux.cc`
    uses `helium-cutefish` as the basename
    (`patches/cutefish/linux/profile-directory.patch`), so the profile is
    `~/.config/helium-cutefish` and the edition does not share
    `net.imput.helium` with stock Helium (no shared bookmarks, extensions or
    singleton socket). Verified against the released binary: its crashpad helper
    runs with `--database=/root/.config/helium-cutefish/Crash Reports`. On other
    desktops the basename stays `net.imput.helium`, so upstream behaviour is
    unchanged. `HELIUM_CONFIG_HOME` still overrides the config directory and
    `--user-data-dir` overrides everything — which is what the render harness
    used, so the captures do not prove the *default* path is chosen when no flag
    is passed; the crashpad path does.
14. **`com.cutefish.helium` is a placeholder reverse-DNS id** — not owned by imput,
    not owned by the Cutefish OS project. Change it before publishing AppStream
    metadata. The metainfo also has no screenshots and a `helium@localhost`
    maintainer address, so `appstreamcli validate` (not installed here) would
    report findings.
15. **`StartupWMClass=Helium`** is what the engine actually reports (measured with
    `xprop`), so a window manager may group the edition with upstream Helium.
    Fixing that means changing branding, which would fork Helium's own identity.
27. **The user-facing display name is `Helium`, not `Helium (Cutefish Edition)`.**
    `Name=` in `package/cutefish/com.cutefish.helium.desktop`, `<name>` in
    `com.cutefish.helium.metainfo.xml` and `APPIMAGETOOL_APP_NAME` in
    `package-cutefish.sh` all say `Helium`, so the Cutefish launcher, the dock and an
    AppImage pool list the plain name. Coexistence does not rest on it: the file id is
    `com.cutefish.helium`, the launcher `/usr/bin/helium-cutefish`, the prefix
    `/opt/helium-cutefish`, the package `helium-cutefish-bin`, the profile
    `~/.config/helium-cutefish` (13) and the AppImage filename
    `helium-cutefish-<ver>-x86_64.AppImage` — the output path is passed to
    `appimagetool` explicitly, so the name change does not move it. Stock Helium's own
    `package/helium.desktop` carries `Name=Helium` too, so a menu that groups by name
    shows two "Helium" entries distinguished by icon and by `GenericName`; that is the
    intended reading of "the application is called Helium", and it is item 15's
    trade-off in a different form.

## Artwork

16. **The application icon is hand-written vector, not a designer's drawing.**
    The scalable hicolor entry is a pure-vector 5357-byte SVG on the toolkit's own
    continuous corner — the plate shape read out of the theme's
    `cutefish-application-plate.svg` (a file in the Yaru-Cutefish icon theme, not
    one this repository carries), panel 4..60 in a 64 box, reused through
    `<defs>`/`<use>` for the fill, the clip, the inner white highlight and the outer
    hairline, so there is one path and four things drawn with it. The emblem is a
    balloon, knot, string and a two-piece fish; the fins and dorsal fin the earlier
    version had were unreadable at 16 px.
    `make_icons.py` rasterises it with `rsvg-convert` into ten PNG sizes (16, 22, 24,
    32, 48, 64, 96, 128, 256, 512), every one read back and checked for dimensions,
    and 16 px was checked for legibility; the AppImage's `.DirIcon` and the hicolor
    tree both come from the 256 px file. `source/helium-cutefish-master.png`, the
    raster original the first version was traced from, is kept for reference only. It
    has not been reviewed by a Cutefish designer.

## The interface defect — fixed, built, photographed

17. **Cutefish caption controls and the Cutefish window frame never mounted.**
    `CreateOpaqueBrowserFrameViewLinux()` in
    `chrome/browser/ui/views/frame/browser_frame_view_factory_views.cc` asks
    `LinuxUiTheme` for a nav-button provider and a window-frame provider only
    inside:

    ```cpp
    if (linux_ui_theme && theme_service_factory->UsingSystemTheme() &&
        !app_uses_wco_or_unframed) { ... }
    ```

    and `ThemeServiceAuraLinux::UsingSystemTheme()`
    (`chrome/browser/themes/theme_service_aura_linux.cc:153`) returns true only
    when a `SystemThemeLinux` supplier of `ThemeType::kNativeX11` — i.e. GTK or
    Qt — is installed. The Cutefish theme is the *fallback* UI with a null
    supplier, so on a Cutefish session the condition is false, Chromium falls
    back to `ViewsNavButtonProvider`, and `GetWindowFrameProvider()` is never
    called. Consequences, all visible in `docs/screenshots/10`–`13`:

    - caption buttons are Chromium's default art, at the trailing edge, not the
      leading-edge close → minimise → maximise plates
      (`cutefish_nav_button_provider.cc`);
    - no rounded top corners, no Cutefish shadow (`cutefish_window_frame_provider.cc`);
    - `patches/cutefish/linux/window-frame.patch` returns both providers from
      `FallbackLinuxUi`, and `gn check`/compile checks pass, but nothing in the
      tree reaches them.

    The fix is to widen that condition, and it is now in the tree as the ninth
    patch, `patches/cutefish/linux/native-frame-theme.patch`:

    ```cpp
    const bool uses_desktop_theme =
        theme_service_factory->UsingSystemTheme() || cutefish::IsCutefishDesktop();
    if (linux_ui_theme && uses_desktop_theme && !app_uses_wco_or_unframed) { ... }
    ```

    plus `"//ui/cutefish:desktop"` in the `is_linux` deps of
    `source_set("browser_frame_view_factory_views")`. With the gate open,
    `BrowserFrameViewLinuxNative` and `BrowserFrameViewLayoutLinuxNative` take
    `GetFrameButtonStyle()`, `CaptionButtonY()`, `GetRestoredCornerRadiusDip()`
    and `GetWindowCaptionSpacing()` from these providers, so the leading-edge
    close → minimise → maximise plates and the rounded frame are the toolkit's.
    The series roundtrip (470 patches), `lint.py` and `check_patch_files.py` pass
    with it applied — `TESTING.md` §2, `docs/logs/validate-series-native-frame.log`.

    It has now been compiled and rendered. Build run 51499650624 shipped it in
    release `0.23.4.1-cutefish-b2`, and `docs/screenshots/10`–`13` were re-shot from
    those binaries on 2026-12-24: the caption buttons are at the leading edge, the
    plates are the toolkit's, and the window has an outer frame band with rounded
    corners. What the same captures show is that the fix is incomplete — see 25.

25. **The caption strip and the window corners painted black — fixed in source.**
    With the gate open the frame view takes over the leading area, but nothing fills
    in the surface behind the buttons: in the re-shot captures, pixels (0,0)…(6,6)
    are `srgb(0,0,0)` in both themes and the strip between the plates reads `#141415`
    (light) / `#060606` (dark), where the toolkit's own window shows the titlebar
    colour `#1C1C1D` with plates at `#272728`. Measurements and the exact
    coordinates: `docs/RENDERING.md` §1.

    It was two defects, and neither needed a new patch:

    - `CutefishWindowFrameProvider::IsTopFrameTranslucent()` returned
      `!solid_frame_`, which for a browser window is always true. That answer is not
      a hint: it becomes `BrowserFrameViewLinuxNative::GetTranslucentTopAreaHeight()`
      (`browser_frame_view_linux_native.cc:40`), which
      `desktop_window_tree_host_linux.cc` and
      `browser_desktop_window_tree_host_linux.cc` subtract from the argument to
      `SetOpaqueRegion()` — so the whole 44 DIP bar was declared non-opaque. It now
      returns false, as `WindowFrameProviderGtk` does for an opaque theme
      (`!solid_frame_ && HeaderIsTranslucent(type_)`,
      `ui/gtk/window_frame_provider_gtk.cc:235`); the soft corners are unaffected,
      they come from `GetTopCornerRadiusDip()`.
    - The bar's own colours carried an alpha. `4757c660` laid `kColorFrame*` and
      `kColorToolbar` flat; the pixels behind the caption row are then filled by
      `BrowserView::FrameColorsChanged()`'s `GetWidget()->SetBackgroundColor(kColorToolbar)`
      (`browser_view.cc:6581`) rather than being left to the window background, so
      what shows through the plates' transparent shadow band is the bar colour, not
      black or the desktop.

    Release `0.23.4.1-cutefish-b2` pins the submodule at `54fdfe6d`, one commit
    before `4757c660`, so none of this is in a released binary yet and the black
    band is still what a download shows. What is *claimed* here is that the two
    defects are identified in source and that the series and the sources pass every
    local gate — `tools/cutefish/validate_series.sh` (474 patches,
    `VALIDATE_EXIT=0`/`PUSH_EXIT=0`), `devutils/lint.py` and `syntax_check.py` over
    all eight Cutefish `.cc` files. What is *not* claimed is a rendered result: no
    build has been run since, and the captures above stay in place until they are
    re-shot.

    Along the same row, the plates' spacing was wrong for a separate reason and is
    fixed with them: `GetInterNavButtonSpacing()` is applied by Chromium between the
    *images* while `kControlSpacing` is a gap between the visible controls, and each
    image carries `kControlShadowMargin` of transparent band on either side, so the
    discs came out 18 DIPs apart against a 14 DIP leading inset — uneven padding
    both ways. The vertical centring needed no change: with the 44 px bar
    (`ui/top-bar-geometry.patch`, `TOOLBAR_INTERIOR_MARGIN` = (44 − 28) / 2) the
    arithmetic in `RedrawImages()` already yields 20 DIP plates in 30 DIP images and
    a 7 DIP top margin, i.e. centred in the bar. Both are `docs/CUTEFISH-UI.md`.

26. **The vertical tab strip was transparent — fixed in source.**
    `cutefish_chrome_color_mixer.cc` set `kColorTabBackgroundInactiveFrameActive`
    and `...Inactive` to `SkColorSetA(base.window_tab_bar_track, 0)`. For the
    horizontal strip that is right — `TabStrip::OnPaint()` (`ui/tab-strip.patch`)
    paints the track behind an unchosen tab, and the tab deliberately paints nothing.
    The vertical strip paints no track behind its row:
    `VerticalTabStripRegionView` gives its surface a `CustomCornersBackground` built
    from `FrameTheme()` and `ToolbarTheme()` (`vertical_tab_strip_region_view.cc:202`),
    and the tab pills themselves are drawn from those same colour ids — so a fully
    transparent inactive tab showed whatever
    was behind the view, and the `window_tab_bar_selected` used for the active,
    selected and outline ids (white at 0.80 light / 0.13 dark) and the
    `window_tab_bar_track` used for `kColorNewTabButtonCRBackground*` let the tab text
    and "+ New Tab" read as floating. The mixer now flattens every layer of the
    toolkit's stack onto the layer under it with `cutefish::BlendOver()` — rail,
    raised pill, hover, outline — so no tab colour id carries an alpha and the
    vertical container and its pills are opaque in both themes. The horizontal strip
    is unchanged by construction: the flattened colour is the same pixel the track
    used to compose over an opaque bar.

    No tenth patch was needed for this and none was written; the patch count stays
    at thirteen. The vertical pills' radius is not ours to patch either —
    `LayoutConstant::kVerticalTabCornerRadius` is already 8, the Cutefish pill radius.
    Not in any released binary, for the same reason as 25, and the 42 px favicon rail
    the spec asks for is still unimplemented (see §"Design gaps", item 7).

## Untested because there is no real Cutefish session

18. **The D-Bus path has talked to a stand-in, not to `cutefish-services`.**
    `CutefishSettings::StartWatching()` was exercised against
    `tools/cutefish/cf_appearance.py`, which serves the same bus name, object
    path, interface and property names and types: the browser issued
    `NameHasOwner`, `GetNameOwner` and `GetAll` on the session bus (seen in
    `dbus-monitor`), and startup state was applied. Live
    `PropertiesChanged` → repaint succeeded twice (1,474,300 pixels changed) and
    did not repaint in three of four later flips, so the repaint path is
    demonstrated but not reliable without the real service. The interface names,
    property names and design tokens were read out of
    `cutefish-toolkit/src/ui/appearance.cpp`, `theme.h`, `button.cpp`,
    `menu.cpp`, `window.cpp`, `window_tab_bar.cpp`, `scroll_bar.cpp`,
    `combo_box.cpp`, `text_field.cpp`, `dialog_window.cpp`, `toolkit_colors.cpp`
    and `geometry.cpp`; none of it has been compared against a rendered Cutefish
    widget.
19. HiDPI scaling (`ScaleValue()`) and the dark-mode ramps are computed from the
    toolkit's HSV-value model but not compared against a rendered Cutefish widget.
20. Wayland vs X11 behaviour of the frame provider, and interaction with the
    Cutefish compositor's own decorations, are unverified. All captures are X11
    under Xvfb + openbox; the edition has never run on Wayland, which is what
    Cutefish OS uses.

## Deliberately not done

21. No Chromium rewrite, no WebView, no second architecture, no extension-based
    theming — per the brief.
22. No changes to privacy, networking, extensions, uBlock, DRM or the updater: the
    edition is interface-only, so upstream's security posture and
    `package/README.md` rules (no `--no-sandbox`, no `is_cfi=false`) still hold.
23. **The build workflow has run and works.**
    `.github/workflows/build-cutefish.yml` + `build-cutefish-steps.yml`,
    `.github/actions/submodule-cutefish`, `.github/actions/package-cutefish` and
    `package/cutefish/docker-package-cutefish.sh` produced the released
    artefacts, after three of their own faults were found: the Docker image
    artifact expired before the last jobs needed it (retention raised to 90 days),
    the build-cache tar was packed with GNU tar defaults, which siso could
    not reuse (`tar --format=pax`), and attempt 1 of run 53014186726 died in
    `prep` on `Unable to download artifact(s): Artifact not found for name:
    docker-image-x86_64` although the same job had uploaded that artifact minutes
    earlier — `.github/actions/build` downloads the image the very job calling it
    produced, so the two can lose a race. Only the first two are fixed in the
    tree; the third was cleared by rerunning the failed jobs, and attempt 2 got
    past that step, so the guard in the action is still open.
    The workflow expects both forks under the same GitHub owner and checks out
    `https://github.com/<owner>/helium.git` for the submodule, at the gitlink this
    repo records.

    The build of the fixed tree failed on its own, not on the workflow: run
    53014186726 got 4h17m and 34397 of 72569 edges before clang's
    `-Wunused-function` — an error under `-Werror` — reported a `White()` helper
    left in an anonymous namespace by `4757c660`. `tools/cutefish/syntax_check.py`
    now looks for exactly that class of defect, because `-fsyntax-only` cannot see
    it (g++ emits `-Wunused-function` from the middle end) and a series validation,
    a lint pass and a patch-format check had all let it through.
24. **There is deliberately no apt repository, and the release publisher has so
    far only run as a dry run.** Two halves:

    - `deb-repo.yml`, inherited from upstream, signs an apt repository and needs
      `GPG_PRIVATE_KEY` / `GPG_PASSPHRASE`, which this fork does not have
      (`pubkey.asc` in the tree is upstream's key, not ours). It failed every
      release (`Update deb repo`, runs 51274242587 / 51274242548). Its first step
      now detects the missing secret and the job ends with a notice; set both
      secrets and swap `pubkey.asc` and the signing steps run unchanged. No
      unsigned apt repo is published, deliberately. The gate does not retroact:
      a `release` event runs the copy of `deb-repo.yml` that lives in the *tagged*
      commit, so publishing `0.23.4.1-cutefish-b2` (tag at `4b12c1a`, before the
      gate) still started two red runs, 51594590330 and 51594590554. Releases of
      commits at or after `88e716b` are quiet.
    - `publish-cutefish.yml` + `.github/scripts/publish-cutefish.sh` publish each
      successful build as its own release. It has run four times: twice in
      **dry-run** mode against build run 51081536899 (once on this machine, once on
      GitHub, run 51527640517 — `docs/logs/publish-cutefish-ci-dryrun.log`), then
      twice for real against the green build 51499650624, on GitHub, and **both of
      those failed**:
      `HTTP 403: Resource not accessible by integration` on
      `POST /repos/mockifylab/helium-cutefish/releases`, in the `workflow_run`
      attempt (run 51593463548) and in a hand-started `workflow_dispatch` attempt
      (run 51593895216) alike. Every read step before it had succeeded. The cause is
      not the workflow — it declares `permissions: {actions: read, contents: write}`
      — but the repository's Actions setting
      `default_workflow_permissions: "read"` (read back from
      `GET /repos/mockifylab/helium-cutefish/actions/permissions/workflow`; the
      org-level equivalent answers 404, so it is not an org policy). A `permissions:`
      key can narrow the workflow token, not raise it past that default. Flipping the
      switch is the owner's call and has not been done from here.
      So the release `0.23.4.1-cutefish-b2` exists because the same script was run on
      this machine with a personal token, and that first real run exposed two bugs in
      it — its own asset verification always differed by the checksums file's own
      digest, which also meant it never reached "Marking latest", and a
      `${var#*\t}` that stripped to the first letter *t* instead of the tab,
      mangling the first line of each changelog group. Both are fixed;
      `docs/logs/publish-cutefish-b2.log` has the before/after output and the
      verification of the published bytes. The 0.23.4.1-cutefish release before it
      was made entirely by hand, before the workflow existed.

28. **The package job stopped on its own version number — fixed.**
    Run `53054475818` (`cutefish-edition` at `cd3ae55`) is the run that was supposed to
    produce `b3`.  Both compile jobs went green — `build_part_01` 23:32:23 → 04:43:26
    (5 h 11 m) and `build_part_02` 04:43:29 → 07:29:50 (2 h 46 m), parts 03–10 skipped
    as they were for b2 — so the C++ that stopped run 53014186726 is fixed and the
    binaries exist.  Then `Package .deb, AppImage and tarball` died eight minutes in:

        Exec of /var/tmp/deb-tmp.prep.91701 failed (%prep): 512

    and because `set -e` took the whole step down, all three upload steps were skipped;
    the run carries only `build-cache-x86_64` and `docker-image-x86_64`.  Nothing is
    downloadable from it.

    It is our own file, and it is not Chromium: the first line of
    `package/cutefish/helium-cutefish-bin.spec` read `%define version 0.23.4.1`.
    `mkdeb-cutefish.sh` passes the real version in as `--define "version X"`, read from
    `helium_version.py`, which has been answering **1.2.1** since `version.txt` was
    added — but rpm parses the spec body *after* the command line, so the file's own
    `%define` won, and `Source0` / `%setup -n` named
    `helium-cutefish-0.23.4.1-x86_64_linux.tar.xz` while the tarball the step had just
    written was `helium-cutefish-1.2.1-…`.  The AppImage line in the same log says
    `wrote /repo/build/release/helium-cutefish-1.2.1-x86_64_linux.tar.xz (421580 KiB
    unpacked)` and `Success` for the AppImage, so the failure was never about the build.
    b2 only worked because at `4b12c1a` the number still happened to agree.

    Measured, not guessed, with a tarball renamed to what CI produced
    (`docs/logs/packaging-assets.log`, second-to-last section):

    | check | before | after |
    | --- | --- | --- |
    | `rpmspec --define 'version 1.2.1' -P` → `Version:` | `0.23.4.1` | `1.2.1` |
    | same, `%setup` line | `-n …-0.23.4.1-x86_64_linux` | `-n …-1.2.1-x86_64_linux` |
    | `rpmbuild -bp` (i.e. `%prep`) | `Bad source: …/helium-cutefish-0.23.4.1-x86_64_linux.tar.xz: No such file or directory` | exit 0, tree unpacked |

    The spec now says `%{!?version: %define version 1.2.1}`, which lets the caller's
    macro win and keeps a hand-run `rpmbuild -bb` working.  `package/cutefish/README.md`
    showed a `--define "version $(./scripts/shared.sh … || echo 0.23.4.1)"` that was
    reading the wrong thing entirely; it and the example file names now use the same
    `helium_version.py` call the scripts use.  The AppStream `<releases>` block gained a
    `1.2.1` entry alongside the `0.23.4.1` one.
    Note what this means for the release that follows: the version comes out of the
    artifact names, so the next tag is `1.2.1-cutefish`, not `0.23.4.1-cutefish-b3`.

29. **The released .deb installs no icon at all, and the tarball has no xdg helpers.**
    Same spec, second bug, found while reproducing the first.  `%install` created
    `%{heliumdir}`, `%{_bindir}`, `%{_datadir}/applications` and
    `%{_datadir}/metainfo` and then ran `cp -a icons/hicolor %{buildroot}%{_datadir}/icons/`
    — into a directory that did not exist, so GNU cp put hicolor's *contents* at
    `usr/share/icons/` and none of the `%files` lines matched.  debbuild does not treat a
    missing `%files` entry as fatal; it prints

        cp: cannot stat '…/BUILDROOT/…/usr/share/icons/hicolor/scalable/apps/helium-cutefish.svg'

    and carries on shipping.  That line is in the b2 package job log, and
    `dpkg-deb -c` of the published `helium-cutefish-bin_0.23.4.1-1_amd64.deb` confirms
    the result: `usr/share/icons/`, `usr/share/icons/hicolor/`,
    `…/hicolor/scalable/`, `…/scalable/apps/` — four directories, **zero** files.  So on
    a `.deb` install `Icon=helium-cutefish` in the desktop entry resolves to nothing, and
    has done since the first release.  The rpm path had the identical hole.  Under
    `rpmbuild` the same defect is fatal rather than silent (`error: File not found: …`),
    which is how it was caught here.  Creating `%{_datadir}/icons` in that `mkdir -p` fixes
    it; the rebuilt package lists 11 files under `/usr/share/icons/hicolor/` — ten PNGs
    and the SVG.  The tarball and the AppImage were never affected: their icons ride in
    through `cp -a .` (`/opt/helium-cutefish/icons/hicolor/…`) and the AppDir's own copy.

    The other thing `%install` and the tarball cannot have is
    `package/runtime-files.txt`'s last two entries, `xdg-mime` and `xdg-settings`.
    `cp: cannot stat '/repo/build/src/out/Default/xdg-mime'` is in run 53054475818 *and*
    in the b2 job, and there is nothing to fix in this fork: no target in
    `chrome/BUILD.gn`, no patch in the series, and no file by that name anywhere near the
    top of the tree — they are not build outputs, they belong to the system
    `xdg-utils`, which the spec already Recommends.  `package-cutefish.sh` runs that copy
    loop backgrounded and `wait`s, so a missing entry is a message rather than an error,
    which is why it has never stopped a build.  Recorded here because the tarball
    genuinely lacks two lines of upstream's own file list.
