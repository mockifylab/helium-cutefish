# Testing report

What was actually run, what passed, what could not be tested here. No test below
is reported as passing unless it was executed and its exit status was read.

## Environment

```
Ubuntu 22.04.5, 4 cores (Intel Xeon Platinum), 7.5 GiB RAM, no swap,
16 GiB free on /data (30 G overlay)
gcc/g++ 13.4.0 · Python 3.12.16 · ninja 1.10.1 · quilt 0.66 · git 2.34.1
X display: Xfce on Xvfb :1 (for screenshots of the stock runtime)
```

## 1. Baseline: the real Helium runs

| check | result |
| --- | --- |
| `helium-0.23.4.1-x86_64_linux.tar.xz` sha256 | `05ecfa04c5a3297046156afccb72c3962d2108fa46d9566399e03a763d3fd3fa` |
| launch on Xvfb with a scratch profile | started, CDP reachable |
| `GET /json/version` | `"Browser": "Chrome/159.0.8154.112"` — matches `chromium_version.txt` |
| screenshots | `screenshots/01-stock-helium.png`, `screenshots/02-dark-mode.png` |
| `xprop WM_CLASS` | `WM_CLASS(STRING) = "helium (/tmp/probe)", "Helium"` → the `.desktop` file's `StartupWMClass=Helium` |

This is the upstream binary, not this fork's build — it establishes what the
interface has to match and what the packaging has to describe.

## 2. Patch series

`tools/validate_series.sh` (log: `docs/logs/validate-series-final.log`) runs the
series the way CI does, against an **unpatched** tree:

| step | command | result |
| --- | --- | --- |
| unapply everything | `quilt pop -a` | `POP_EXIT=0`, "No patches applied" |
| validate | `python3 devutils/validate_patches.py -l <tree> -v` | `INFO: Passed validation (468 patches total)`, `VALIDATE_EXIT=0` |
| reapply everything | `quilt push -a` | `PUSH_EXIT=0`, "Now at patch cutefish/ui/webui-tokens.patch" |

An earlier full roundtrip over all 468 patches is in `tools/quilt-roundtrip.log`
(431 KB of patch output, `PUSH_EXIT=0`).

One caveat worth recording: `validate_patches.py` simulates the series from
pristine files, so it must be pointed at a tree whose overlay files are mounted
but whose patches are not applied. Running it against an already-patched tree
reports the first hunks as failures — that is a property of the tool, not a
defect in the patches (this was hit once and re-checked).

The `export/` bundles are checked the same way, from scratch
(log: `docs/logs/reapply-export-bundles.log`): fresh clones, `git checkout` of the
upstream revision, then `git am -3` over the bundle.

| bundle | base | result |
| --- | --- | --- |
| `export/overlay/*.patch` (8) | `e90dedf` | `AM_EXIT=0`; `git diff --stat ff72dd2 HEAD` empty |
| `export/platform/*.patch` (4) | `d55d89c` | `AM_EXIT=0`; `git diff --stat 66c05c7 HEAD` empty |

So the patches alone reproduce both branch tips exactly, on a machine that has
never seen this working tree.

## 3. Upstream devutils

Run from `helium-chromium/`:

| command | result |
| --- | --- |
| `python3 devutils/lint.py` | exit 0 — 11 checks, all `[OK]` (`docs/logs/lint.log`) |
| `python3 devutils/check_patch_files.py` | exit 0 (`docs/logs/check_patch_files.log`) |
| `python3 devutils/validate_config.py` | exit 0 (`docs/logs/validate_config.log`) |
| `python3 utils/mount.py mount --symlink <tree>` | `INFO: Mounted 361 files from .../helium-chromium/chromium` |

`lint.py` includes `a_all_patches_in_series_exist`, `a_all_patches_in_tree_are_in_series`,
`c_all_new_files_have_license_header`, `c_all_new_headers_have_correct_guard` and
`d_no_patch_touches_source_files` — i.e. the seven new patches and the mounted
sources are consistent with the series and with upstream's file rules.

## 4. Compile check of the new C++

No Chromium build exists here (see below), so `tools/syntax_check.py` runs
`g++ -fsyntax-only -std=c++2b` for each new file against the **real** Chromium
159 headers in the tree, with `//third_party/skia`, `//base`, dbus headers and
generated buildflag/mojom stubs on the include path (the stubs are produced by
`tools/mkshim.py` from the in-tree `.gni`/`.mojom` definitions, not invented).

```
OK   chromium/ui/cutefish/cutefish_palette.cc
OK   chromium/ui/cutefish/cutefish_settings.cc
OK   chromium/ui/cutefish/cutefish_glyphs.cc
OK   chromium/ui/cutefish/cutefish_nav_button_provider.cc
OK   chromium/ui/cutefish/cutefish_window_frame_provider.cc
OK   chromium/chrome/browser/ui/color/cutefish_chrome_color_mixer.cc
OK   chromium/ui/views/layout/cutefish_metrics.cc
OK   chrome/browser/ui/tabs/tab_style.cc        (patched file, from the tree)
RESULT: all files pass
```

This proves the code parses and that every Chromium/Skia symbol it names exists
with the signature used. Four real API errors were found this way and fixed:
`base::Environment::GetVar()` needing a `std::array<base::cstring_view, 3>`,
`dbus::MessageWriter::AppendString()` instead of `WriteString()`, `SkRRect::inset()`
instead of the non-existent `makeInset()`, and the removal of
`cc::PaintFlags::setMaskFilter()` in 159 — the caption-button shadow now goes
through `cc::BlurPaintFilter`, following `fe_gaussian_blur.cc:85`.

It does **not** prove linking, GN dependency correctness or runtime behaviour.

## 5. WebUI token patch, demonstrated on the stock runtime

`patches/cutefish/ui/webui-tokens.patch` changes literal CSS values, which a
binary built from the unpatched tree cannot show. `tools/cdp_webui_demo.py`
therefore pushes the identical declarations over CDP into a running stock
Helium (`chrome://settings`): document-level custom properties for the two
var-based tokens, and a `<style>` inside each open shadow root for the literal
ones (`Runtime.evaluate`, then `Page.captureScreenshot`).

```
tab: chrome://settings/
shadow roots patched: 2
wrote screenshots/03-webui-tokens-before.png
wrote screenshots/03-webui-tokens-after.png
```

`screenshots/04-webui-tokens-buttons-diff.png` (before above, after below, 2×) shows the
`cr-button` radius going 8 → 10 px; `screenshots/04-webui-tokens-search-diff.png` does
the same for the search field. This demonstrates the target and the effect; the
patch itself is only proven by section 2 (it applies) and by the tree now
containing the patched values:

```
ui/webui/resources/cr_elements/cr_button/cr_button.css:43:  border-radius: 10px;
ui/webui/resources/cr_elements/cr_dialog/cr_dialog.css:17:  border-radius: var(--cr-dialog-border-radius, 14px);
ui/webui/resources/cr_elements/cr_toast/cr_toast.css:22:   border-radius: 10px;
```

## 6. Packaging and desktop integration

| check | command | result |
| --- | --- | --- |
| desktop file | `desktop-file-validate com.cutefish.helium.desktop` | exit 0, no findings (after removing the unregistered `DesktopEnvironment` category, which the validator rejected) |
| metainfo | `python3 -c "xml.etree.ElementTree.parse(...)"` | well-formed |
| shell scripts | `bash -n` on all five `.sh` files | all OK |
| icon generation | `python3 package/cutefish/make_icons.py` | 10 PNG sizes + scalable SVG written; 16 px and 32 px renders inspected visually |
| spec | reviewed against `package/helium-bin.spec` | not built — `debbuild`/`rpmbuild` are not installed here |
| AppImage | recipe reviewed against `scripts/package.sh` | not built — `appimagetool` is not installed here |

## 7. What was **not** tested

- **No binary was built.** A Chromium build needs ~11 GiB of sources (measured)
  plus an `out/Default` far beyond the 16 GiB free here, and 7.5 GiB of RAM with
  no swap is below what linking needs. Upstream's own CI splits the same build
  into ten 5-hour parts (`.github/workflows/build-steps.yml`,
  `_task_timeout=18000` in `.github/scripts/build.sh`). `docs/BUILDING.md` is the
  hand-off.
- Consequently: no visual runtime test of the new C++ (frame, caption buttons,
  tab pills, colour mixer) — those are verified at source and syntax level only.
- No `views_tests`, `browser_tests`, `color_tests`, no `--gui`/pixel tests, no
  DevTools or extension smoke test: all require the build.
- No GN-level validation (`gn gen`, `gn format`): the tarball has no
  `buildtools/linux64/gn`, and fetching one was not attempted from an
  unverified URL.
- No Cutefish session: `cutefish-toolkit`, `cutefish-compositor` and
  `xdg-desktop-portal-cutefish` were read as sources, not run, so the D-Bus
  client path (`StartWatching`, `PropertiesChanged`) is untested against a live
  `org.cutefish.Services`.
- Privacy/uBlock/extensions/DRM/Widevine/printing: unchanged by this fork (no
  patch touches them), but not re-verified — that needs the build.
- No memory-leak or performance measurement.
