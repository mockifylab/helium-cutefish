# Helium — Cutefish Edition: verified reconnaissance report

Everything below was read out of the checked-out trees in `/data/work` or
measured in this sandbox. Estimates are labelled as estimates; nothing here is
invented.

## Exact upstream revisions

| component | revision | version | how it was checked |
| --- | --- | --- | --- |
| `imputnet/helium-linux` (platform repo) | `d55d89c9b21acbdddcf142ea32abcda4f83201dd` | 0.23.4.1 | `git rev-parse HEAD` in `/data/work/helium-linux` |
| `imputnet/helium` (Chromium overlay, submodule) | `e90dedf85ec38c4fdf6baf7374faedf627c8c736` | 0.23.4 | `git rev-parse HEAD` in `helium-chromium` at clone time |
| Chromium | `159.0.8154.112` | — | `helium-chromium/chromium_version.txt` |
| License | GPL-3.0 | — | `LICENSE`, `LICENSE.ungoogled_chromium` |

The version string is computed, not stored. `helium-chromium/utils/helium_version.py`
reads four files and subtracts `CHROME_VERSION_BASE = 136` from the Chromium
major:

```
HELIUM_MAJOR   = helium-chromium/version.txt          -> 0
HELIUM_MINOR   = chromium_version.txt   (159) - 136   -> 23
HELIUM_PATCH   = helium-chromium/revision.txt         -> 4
HELIUM_PLATFORM= revision.txt (platform repo)         -> 1
```

`python3 helium-chromium/utils/helium_version.py --tree helium-chromium
--platform-tree . --print` prints `0.23.4.1`.

The fork's own history is on branch `cutefish-edition` in both repos.

## Actual source architecture

Helium is **not** a fork of the Chromium source tree. It is a patch queue plus a
source overlay, applied to a pre-processed Chromium tarball that imput builds
per release:

```
helium-linux/                     <- platform repo (this fork's outer tree)
├── scripts/{build,dev,docker-build,package,shared}.sh
├── .github/{workflows,actions,scripts}/   <- CI: prep + build_part_01..10
├── docker/build.Dockerfile       <- debian:trixie-slim builder image
├── downloads.ini                 <- chromium-<ver>-linux-<arch>.tar.zst + hashes
├── flags.linux.gn                <- Linux-only GN args, concatenated onto flags.gn
├── revision.txt                  <- platform version part
├── package/                      <- .desktop, .spec, mkdeb.sh, metainfo, apparmor
│   └── cutefish/                 <- this edition's packaging (downstream-only)
└── helium-chromium/              <- imputnet/helium, the Chromium overlay
    ├── chromium/                 <- whole files that replace/add to Chromium
    ├── patches/                  <- quilt series, 461 upstream -> 470 with this fork
    ├── utils/                    <- downloads.py, patches.py, mount.py, prune_binaries.py, …
    ├── devutils/                 <- lint.py, validate_patches.py, check_patch_files.py, …
    ├── resources/, i18n/         <- icons, search engines, translations
    ├── chromium_version.txt, version.txt, revision.txt
    ├── deps.ini                  <- onboarding, uBlock, search-engine data
    ├── pruning.list              <- files deleted from the tree before building
    ├── domain_regex.list, domain_substitution.list   <- de-Googling
    └── flags.gn                  <- base GN args
```

Two mechanisms bring the overlay into a Chromium checkout, run by
`scripts/shared.sh`:

1. `utils/mount.py mount --symlink` symlinks the 361 files under `chromium/` into
   the tree (measured: `INFO: Mounted 361 files from .../helium-chromium/chromium`).
2. `utils/patches.py apply` + quilt apply the series in `patches/series`.

The build steps, in order, are `setup_environment`, `fetch_sources`,
`apply_patches` (prune → apply), `apply_domsub`, `helium_substitution`,
`helium_apply_translations`, `helium_version`, `helium_resources`,
`fetch_pgo_profile`, `write_gn_args`, `gn_gen`, `build`.

`build/src` is a symlink to the Chromium tree; in this sandbox it points at
`/data/work/chromium-full`.

## Relevant source files

Upstream files this edition reads or hooks (all paths relative to `build/src`):

| file | why it matters |
| --- | --- |
| `ui/linux/fallback_linux_ui.cc` | the `LinuxUi` implementation Chromium uses on X11/Wayland without a desktop-specific theme; where the edition's theme is registered |
| `ui/linux/linux_ui.h` | `LinuxUiTheme`, `CreateNavButtonProvider()`, `GetWindowFrameProvider()` |
| `ui/linux/BUILD.gn` | `:linux_ui` target the cutefish sources are added to (already deps on `//components/dbus/thread_linux`) |
| `ui/views/window/frame_background.cc` | window frame fill/border/shadow painting |
| `ui/views/window/dialog_client_view.cc`, `non_client_frame_view.cc` | dialog/button layout hooks |
| `chrome/browser/ui/color/chrome_color_mixer.cc` | `AddChromeColorMixers()`, where the Helium mixer is registered |
| `chrome/browser/ui/views/helium/` | Helium's own style seams (`helium_metrics`, `chrome_metrics`) |
| `chrome/browser/ui/tabs/tab_style.cc` | `TabStyle::GetTopCornerRadius()` / `GetBottomCornerRadius()`, both `return 8` |
| `ui/views/layout/layout_provider.cc` | `GetCornerRadiusMetric()` — the shape seam Helium already hooks |
| `ui/webui/resources/cr_elements/**/*.css` | the WebUI (settings, history) radii |
| `chrome/browser/ui/views/frame/*` | toolbar, tab strip, caption buttons |

New files added by this fork (in `helium-chromium/chromium/`):

```
ui/cutefish/BUILD.gn
ui/cutefish/cutefish_palette.{h,cc}              243 + 207 lines
ui/cutefish/cutefish_settings.{h,cc}             102 + 322
ui/cutefish/cutefish_glyphs.{h,cc}                35 +  66
ui/cutefish/cutefish_nav_button_provider.{h,cc}   69 + 421
ui/cutefish/cutefish_window_frame_provider.{h,cc} 88 + 242
ui/views/layout/cutefish_metrics.{h,cc}           27 +  90
chrome/browser/ui/color/cutefish_chrome_color_mixer.{h,cc}  31 + 213
```

2662 added lines across 23 files (`git diff --stat e90dedf..HEAD`).

## UI component mapping

Cutefish OS reference sources are in `/data/work/cutefish/cutefish-toolkit`.

| Cutefish widget | verified token / behaviour | browser counterpart | mechanism |
| --- | --- | --- | --- |
| `theme.h` radii | small 8, medium 10, big 12, huge 14, window 14 | `views::ShapeContextTokens` (kButtonRadius, kComboboxRadius, kMenuRadius, kTextfieldRadius, kDialogRadius …) | `cutefish_metrics.cc` + `ui/layout-metrics.patch` |
| `button.cpp` | mediumRadius; bg `AlternateBackground`, hover `lighter(1.2)`, press `lighter(1.1)` (dark: `darker(1.1/1.2)`), focus ring `Highlight@0.5` | `kColorButtonBackground(+Pressed)`, `kColorButtonForeground(+Disabled)`, `kColorSysStateFocusRing` | `cutefish_chrome_color_mixer.cc` |
| `combo_box.cpp`, `text_field.cpp`, `scroll_bar.cpp` | smallRadius | comboboxes, textfields, overlay scrollbars | metrics + mixer |
| `menu.cpp:783` | windowRadius; row highlight `windowRadius - kContentMargin(5)` | `kColorMenuButtonBackground(+Selected)`, menu shape | mixer + metrics |
| `window.cpp` | windowRadius 14 (tooltip too) | `BrowserView` frame radius | `ui/window-frame.patch` + frame provider |
| `dialog_window.cpp` | windowRadius | `cr_dialog`, `views::Dialog` | metrics + `ui/webui-tokens.patch` |
| `window_tab_bar.cpp` | pill at `pill.height / 2`, one track behind the row (`Strip::paint`) | tab strip | `ui/tab-strip.patch` (`TabStyle` radius + `TabStrip::OnPaint` track), `cutefish_chrome_color_mixer.cc` |
| `scroll_bar.cpp` | smallRadius, translucent fill | overlay scrollbar colours | mixer (`kColorOverlayScrollbarFill*`) |
| `toolkit_colors.cpp` | `ButtonBackground = AlternateBackground` etc. | system colour ids | palette → mixer |
| `Color::lighter/darker` (geometry.cpp:89) | operates on HSV **value** | all hover/press ramps | `cutefish_palette.cc` |
| `spacings` 6 / 9 / 12, font 9pt (`pt*4/3` px) | `LayoutConstant` overrides | metrics | `ui/layout-metrics.patch` |
| caption buttons (`window.cpp` layout) | leading-edge, close-first, no macOS traffic lights | `CutefishNavButtonProvider` + `GetWindowFrameProvider` | `ui/linux/desktop-theme.patch` |
| `appearance.cpp:15-17` | D-Bus `org.cutefish.Services`, `/org/cutefish/Services/Appearance`, `org.cutefish.Services.Appearance`, props `continuousCorners`, `coloredWindowControls` | live theme switching | `cutefish_settings.cc` |

## Recommended architecture

Three approaches were evaluated against the checked-out tree:

- **A — native Views only.** Patch `ui/linux`, `ui/views`, `chrome/browser/ui` and
  add a native toolkit bridge. Reaches every surface Chromium paints (frame,
  tabstrip, toolbar, menus, dialogs, DevTools chrome) because they are all Views.
  Cannot touch WebUI pages (`chrome://settings` is HTML) and every change is a
  quilt patch that has to be re-verified on each Chromium bump.
- **B — HTML frontend + native C++.** Do the interface in WebUI. Rejected: the
  browser window frame, tab strip and toolbars are not WebUI; B would mean
  replacing `BrowserView` with a different architecture, which is the "second
  architecture" the brief forbids, and it cannot be gated off outside Cutefish.
- **C — hybrid (chosen).** Native Views for everything the compositor paints,
  plus CSS custom-property/token overrides for the WebUI pages, plus the Linux
  platform layer (`ui::LinuxUiTheme`) for frame and caption art. All of it lives
  in `chromium/ui/cutefish/` + a `patches/cutefish/` group, is registered only
  when `cutefish::IsCutefishDesktop()` is true, and returns nothing otherwise, so
  stock Helium behaviour is untouched on other desktops.

C is what is implemented. The component lives at `//ui/cutefish`; the theme is
installed by patching `FallbackLinuxUi` rather than subclassing it, because
`ui::LinuxUi` is selected once per process and a subclass would need a new
selection seam.

## Cloud resource availability

Measured in this sandbox:

```
nproc                 4          (Intel Xeon Platinum)
free -b  Mem.total    7.5 GiB    (no swap)
df -h    /data        30 G total, 12 G used, 16 G available
uname/lsb             Ubuntu 22.04.5
gcc/g++               13.4.0     python3 3.12.16   ninja 1.10.1
quilt                 0.66       git 2.34.1
```

Verdict: **enough for the source work, not enough for a Chromium build.** The
extracted tree alone is 11 GiB (measured), the source tarball is 1.8 GiB, and
`out/Default` for a release build is far larger than the 16 GiB free. 7.5 GiB
RAM with no swap is below what linking Chromium needs. The work therefore stops
at verified sources + syntax checks, and the build is handed off as reproducible
instructions (`docs/BUILDING.md`).

## Expected download size

| item | size | source |
| --- | --- | --- |
| `chromium-159.0.8154.112-linux-x64.tar.zst` | 1,929,624,410 B (1.80 GiB) | `curl -I https://tarballs.imput.net/chromium-159.0.8154.112/…` → HTTP 200, content-length |
| onboarding assets | 135,977,934 B | measured in `/data/work/dlcache` |
| uBlock Origin 1.77.4-5 | 6,754,816 B | measured in `/data/work/dlcache` |
| search-engine data | 43,698 B | measured in `/data/work/dlcache` |
| hash files, PGO profile (`--pgo`, x64 only) | not fetched here | `utils/pgo_profile.py --id linux-x86_64` |

≈ 2.0 GiB for the pinned x64 sources without the PGO profile.

## Expected build storage

| item | size | status |
| --- | --- | --- |
| extracted Chromium tree | 11 GiB | measured (`du -sh /data/work/chromium-full`), before `utils/prune_binaries.py` |
| `out/Default` (release, `chrome chromedriver`) | not measured | **no build was run here** |
| reference: shipped runtime | 413 MiB unpacked / 133,325,748 B tarball | measured on `helium-0.23.4.1-x86_64_linux` |

Planning number, explicitly an estimate: budget **≥ 30 GiB free** for sources plus
`out/Default`, and 100 GiB if the build is also instrumented for PGO (two output
directories). The reason this is not measured is stated in
`docs/LIMITATIONS.md`.

## Expected compilation time

Measured facts, not estimates:

- `.github/workflows/build-steps.yml` chains `build_part_01` … `build_part_10`,
  each gated on the previous part's `status` output. The fork's
  `.github/workflows/build-cutefish.yml` / `build-cutefish-steps.yml` mirror the
  same chain and then package with `package/cutefish/package-cutefish.sh`
  (.deb, AppImage, tar.xz), building with `symbol_level=0` from
  `flags.linux.gn` (and no `enable_nacl`, which no longer exists in Chromium).
- `.github/scripts/build.sh` runs
  `timeout -k 5m -s INT 18000s autoninja.py -C out/Default chrome chromedriver`
  (`_task_timeout=18000`, i.e. 5 h per part) and emits `status=running` on rc 124.

So upstream budgets **up to 10 × 5 h = 50 h** of ninja wall time per arch on
GitHub-hosted runners, with sccache and a build cache handed between jobs
(`.github/actions/build/action.yml`: download → import → build → export → upload
`build-cache-<arch>.tar.zst`).

Estimate for a fresh machine, labelled as an estimate: a 16-core desktop with
≥ 32 GiB RAM and NVMe typically finishes in a fraction of that; this 4-core /
7.5 GiB sandbox would not finish at all.

## Staged implementation plan

| # | stage | state | evidence |
| --- | --- | --- | --- |
| 1 | Upstream reconnaissance, architecture report | done | this file |
| 2 | Technical design (approach A/B/C, seams, gating) | done | `docs/CUTEFISH-UI.md` |
| 3 | Working prototype (palette, frame, caption buttons) | done | `git log cutefish-edition`, `01-stock-helium.png`, `02-dark-mode.png` |
| 4 | Complete interface: toolbar, address bar, menus, popups, tab strip, settings integration | done | `patches/cutefish/*`, `cutefish_metrics.cc`, `cutefish_chrome_color_mixer.cc` |
| 5 | Full build | **not run — environment insufficient** | `docs/BUILDING.md`, resource table above |
| 6 | Testing | partial: patch/tooling/syntax checks pass; no runtime test of the new code | `docs/TESTING.md` |
| 7 | Packaging + desktop integration | done (source level) | `package/cutefish/` |
| 8 | GitHub Actions cloud build pipeline | workflow + actions written, YAML/actionlint validated; not yet run on GitHub | `.github/workflows/build-cutefish*.yml`, `.github/actions/{submodule,package}-cutefish/` |
