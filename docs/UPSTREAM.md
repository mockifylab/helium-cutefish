# Staying on top of upstream

This fork is a downstream branch, not a rewrite: `cutefish-edition` in
`helium-linux` plus `cutefish-edition` in the `helium-chromium` submodule, on top
of `imputnet/helium` `e90dedf85ec38c4fdf6baf7374faedf627c8c736` (0.23.4) and
`imputnet/helium-linux` `d55d89c9b21acbdddcf142ea32abcda4f83201dd` (0.23.4.1).

## What is ours, and therefore what can break

| ours | kind | breakage risk on an upstream bump |
| --- | --- | --- |
| `helium-chromium/chromium/ui/cutefish/**` | whole files, mounted | none from upstream — nothing upstream to merge |
| `chromium/ui/views/layout/cutefish_metrics.*` | whole file | low |
| `chromium/chrome/browser/ui/color/cutefish_chrome_color_mixer.*` | whole file | medium: reads ui colour ids that do get renamed |
| `patches/cutefish/linux/desktop-theme.patch` | hook in `ui/linux/linux_ui_factory.cc` | **high** — that file is small and upstream edits it when the UI-selection logic changes |
| `patches/cutefish/linux/window-frame.patch` | hook in `ui/linux/fallback_linux_ui.cc` | **high** — we implement two methods that upstream left empty; if upstream fills them, the hunks conflict by design and must be merged by hand |
| `patches/cutefish/linux/desktop-appearance.patch` | hook in `chrome_browser_main_extra_parts_views_linux.cc` | medium |
| `patches/cutefish/ui/chrome-colors.patch` | hook in `chrome_color_mixers.cc` | medium — Helium's own mixer registration order matters |
| `patches/cutefish/ui/layout-metrics.patch` | hook in `ui/views/layout/layout_provider.cc` | medium — Helium already hooks the same function |
| `patches/cutefish/ui/tab-strip.patch` | hook in `chrome/browser/ui/tabs/tab_style.cc`, plus `OnPaint()` in `chrome/browser/ui/views/tabs/tab_strip.{h,cc}` | **high** — Chromium touches tab geometry every release, and `tab_strip.cc` is large and busy |
| `patches/cutefish/linux/profile-directory.patch` | hook in `chrome/common/chrome_paths_linux.cc` | low — small, rarely edited function |
| `patches/cutefish/ui/webui-tokens.patch` | five `.css` files under `ui/webui/resources/cr_elements/` | **high** — pure line-context matching against files that Material refreshes often |
| `patches/cutefish/linux/native-frame-theme.patch` | the `UsingSystemTheme()` gate in `CreateOpaqueBrowserFrameViewLinux()` in `chrome/browser/ui/views/frame/browser_frame_view_factory_views.cc`, plus one `is_linux` dep in that directory's `BUILD.gn` | **high** — that function is exactly where upstream puts new frame-selection logic (WCO, unframed apps), so the context moves; it also changes which `BrowserView` subclass the Linux browser window uses, so every caption/screenshot check has to be re-run, not just the patch |
| `patches/series` (9 appended lines) | metadata | low |
| `package/cutefish/**`, `docs/**` | platform repo | none |

## Routine: same Chromium, new upstream commits

`scripts/dev.sh` already implements this (`he pull`):

```sh
source scripts/dev.sh
he pull      # quilt pop -a; git stash; fetch; rebase origin/main; stash pop;
             # utils/mount.py mount; quilt push -a --refresh
```

Then re-run the gate below and re-commit. With `quilt push -a --refresh` a patch
whose context merely shifted gets rewritten automatically; only real semantic
conflicts stop the loop.

## Routine: new Chromium version

1. In `helium-chromium`, bump `chromium_version.txt` (and `version.txt` /
   `revision.txt` per upstream's scheme — `utils/helium_version.py` derives the
   Helium version from them, `HELIUM_MINOR = chromium_major - 136`).
2. In `helium-linux`, reset `revision.txt` to the new platform revision and clear
   the download stamps (`build/src/.downloaded.stamp`, `.patched.stamp`, …) so
   `fetch_sources` pulls the new `chromium-<ver>-linux-<arch>.tar.zst`.
3. `he setup` (or `./scripts/build.sh`) and work the series from the top:

   ```sh
   cd build/src
   quilt push -a
   # on a rejected hunk:
   quilt push            # stops at the failing patch
   # fix by hand, then
   quilt refresh
   quilt push -a
   ```

4. Expect the four high-risk patches above to need real work:
   - `webui-tokens`: re-check each of the five files for renamed custom properties
     (`--cr-card-border-radius` etc.) and for radii that moved into
     `--sys-*` tokens; the goal is the same numbers (button 10, dialog/menu 14,
     search field 8), not the same line numbers.
   - `tab-strip`: re-read `TabStyle::GetTopCornerRadius()`; if upstream parameterises
     it, keep `CutefishTabPillRadius()` as the Cutefish branch only. Also check
     `TabStrip` still has `tab_container_`, `GetTabCount()` and
     `GetTabAtModelIndex()` for `TabStrip::OnPaint()`, and whether upstream added
     its own `OnPaint` (merge ours with it, do not replace).
   - `profile-directory`: re-check `GetDefaultUserDataDirectory()` still uses
     `data_dir_basename` before `GetChannelSuffixForDataDir()`.
   - `window-frame`: if upstream implements `SetColorScheme`/`SetAccentColor`,
     merge our `CutefishSettings::Set*` calls into their body instead of replacing it.
   - `desktop-theme`: verify `GetDefaultLinuxUiAndTheme()` still has the toolkit
     switch we insert ahead of; if a real Cutefish `LinuxUi` ever lands upstream,
     drop this patch and follow it.
5. Re-check the colour ids used by `cutefish_chrome_color_mixer.cc` against
   `ui/color/ui_color_mixer.h` / `chrome/browser/ui/color/chrome_color_ids.h` —
   renamed ids compile as errors, so `tools/syntax_check.py` catches them.

## Gate before every merge

```sh
cd helium-chromium
python3 devutils/lint.py                              # series/file-rule consistency
python3 devutils/check_patch_files.py                 # no patch touches a mounted file
python3 devutils/validate_config.py                   # GN config sanity
python3 devutils/validate_patches.py -l ../build/src -v   # full series against pristine files
cd .. && python3 utils/mount.py mount --symlink build/src
python3 /path/to/tools/syntax_check.py \
    chromium/ui/cutefish/*.cc chromium/ui/views/layout/cutefish_metrics.cc \
    chromium/chrome/browser/ui/color/cutefish_chrome_color_mixer.cc
```

(`tools/syntax_check.py` and `tools/mkshim.py` are the sandbox's stand-in for a
real build; on a machine that can build, replace that last line with
`he build`.)

## Keeping future rebases cheap

- One concern per patch, so a conflict costs one patch and not the group.
- Prefer the seams Helium already made (`LayoutProvider::GetCornerRadiusMetric`,
  `AddChromeColorMixers`, `HeliumMetrics`) — those files are already fork-touched
  upstream, so our hunks sit next to theirs rather than fighting them.
- Whole files in `chromium/` instead of patches wherever possible: mounted files
  never conflict.
- Everything behind `cutefish::IsCutefishDesktop()`; nothing is allowed to change
  behaviour on another desktop, which keeps upstream review plausible and keeps
  our patches out of the way of Helium's own styling.
- Keep the group at the end of `patches/series`; never interleave.

## Upstreaming

The parts a maintainer might take are the two empty-method implementations
(`FallbackLinuxUi::SetColorScheme`, `SetAccentColor`) and the
`WindowFrameProvider`/`NavButtonProvider` plumbing, because those are generic
"desktop provides art" gaps rather than Cutefish-specific styling. The palette,
metrics and WebUI radii are downstream taste and should stay downstream.
Upstream's `CONTRIBUTING.md` asks for an issue first for non-trivial changes — and
explicitly bans AI-generated issue/PR text, so any submission has to be written
and understood by a person.
