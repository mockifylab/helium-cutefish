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
2. **The interface now renders, and two things in it are not ours.** See
   `docs/RENDERING.md` for the five captures and their provenance. The tab-strip
   track, the pill radii, the colour mixer, the WebUI tokens and the dark/light
   switch are visible in them. The **caption controls and the client-side frame
   are not** — see item 17, the one real defect left in the released binary. A
   ninth patch fixes it in source and is waiting on the next build.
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

6. **No compositor blur.** Chromium has no client for the Cutefish compositor's
   blur, and the tree contains neither an `org.cutefish.Compositor` D-Bus blur
   method nor a `ext_background_effect` protocol
   (`grep -rn "cutefish_surface_blur\|ext_background_effect" build/src` finds
   nothing). The frosted look is therefore a flat translucent tint.
7. **The tab-strip track is now visible, and only partly right.**
   `14-tabstrip-ab.png` shows it: one pill-shaped track behind the whole row,
   from `TabStrip::OnPaint()`
   (`patches/cutefish/ui/tab-strip.patch`, inside `#if BUILDFLAG(IS_LINUX)` and
   behind `cutefish::IsCutefishDesktop()`, using
   `palette.window_tab_bar_track`), with the inactive tab fill transparent in
   `cutefish_chrome_color_mixer.cc` so the track shows through. What is not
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

## Artwork

16. **The application icon is hand-written vector, not a designer's drawing.**
    The scalable hicolor entry is now a pure-vector 5.4 KB SVG on the toolkit's
    64-unit plate (`cutefish-application-plate.svg`, panel 4..60, continuous
    corners) with gradients and flat fish/balloon/fin shapes;
    `make_icons.py` rasterises it with `rsvg-convert` into the ten PNG sizes and
    all ten were checked for dimensions and legibility (16 px is legible). The
    old AI raster master is kept in `source/` for reference only. It has not
    been reviewed by a Cutefish designer.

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

25. **The caption strip and the window corners paint black.** With the gate open the
    frame view takes over the leading area, but nothing fills in the surface behind the
    buttons: in the re-shot captures, pixels (0,0)…(6,6) are `srgb(0,0,0)` in both
    themes and the strip between the plates reads `#141415` (light) / `#060606` (dark),
    where the toolkit's own window shows the titlebar colour `#1C1C1D` with plates at
    `#272728`. `BrowserFrameViewLinux::OnPaint` paints that region from
    `frame_background()`, which no Cutefish code supplies a colour for, so the plate
    art from `cutefish_nav_button_provider` composites onto black — legible in light
    mode, nearly invisible in dark. Fixing it means a tenth patch that gives the native
    Linux frame a caption background from `cutefish_palette`, which means another
    ~10-hour build; it is not in any released binary. Measurements and the exact
    coordinates: `docs/RENDERING.md` §1.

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
    artefacts, after two of their own faults were fixed: the Docker image
    artifact expired before the last jobs needed it (retention raised to 90 days)
    and the build-cache tar was packed with GNU tar defaults, which siso could
    not reuse (`tar --format=pax`). The workflow expects both forks under the same
    GitHub owner and checks out `https://github.com/<owner>/helium.git` for the
    submodule, at the gitlink this repo records.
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
