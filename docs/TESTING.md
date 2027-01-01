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
| validate | `python3 devutils/validate_patches.py -l <tree> -v` | `INFO: Passed validation (469 patches total)`, `VALIDATE_EXIT=0` |
| reapply everything | `quilt push -a` | `PUSH_EXIT=0`, "Now at patch cutefish/linux/profile-directory.patch" |

469 = 461 upstream + 8 cutefish patches. An earlier full roundtrip over the 468
patches before `profile-directory.patch` was added is in
`tools/quilt-roundtrip.log` (431 KB of patch output, `PUSH_EXIT=0`).

`linux/native-frame-theme.patch` — the ninth cutefish patch, the one that opens
the `CreateOpaqueBrowserFrameViewLinux` gate so the caption and frame providers
actually mount — was added after that run, and the same script was executed again
against the now-470-patch series (log: `docs/logs/validate-series-native-frame.log`):

| step | result |
| --- | --- |
| `quilt pop -a` | `POP_EXIT=0`, "No patches applied" |
| `validate_patches.py -l <tree> -v` | `INFO: Passed validation (470 patches total)`, `VALIDATE_EXIT=0` |
| `quilt push -a` | `PUSH_EXIT=0`, "Now at patch cutefish/linux/native-frame-theme.patch" |

470 = 461 upstream + 9 cutefish patches. What this does **not** prove is the
behaviour: the patch changes which `BrowserView` subclass is constructed, so the
window geometry it produces has only been checked against the toolkit sources,
not against a render. See `LIMITATIONS.md` item 17.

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
| `export/overlay/*.patch` (18, was 12 then 17) | `e90dedf` | `AM_EXIT=0`, 18 commits replayed; tree `0f7deb66…` identical to the tree of `61d14d6b` |
| `export/platform/*.patch` (39, was 24 then 35 then 37) | `d55d89c` | `AM_EXIT=0`, 39 commits replayed, tip subject "cutefish/package: stop the spec from overruling its own version, and pack the icons", gitlink recorded as `160000 commit 61d14d6b…`; `diff -r` of the replay against `git archive` of the tip — excluding `.git`, `build/`, the submodule and `export/` — reports only the empty `helium-chromium/` directory a clone leaves behind |

So the patches alone reproduce both branches, on a machine that has never seen this
working tree. Since today the platform bundle is generated with
`-- . ':(exclude)export'`, which changes what "reproduce" means and why that is the
honest version:

* The bundle no longer contains bundle bytes. Each earlier refresh embedded the
  previous one — the set had grown to 30 MB and one patch was 89,649 lines of other
  patches. Excluded, it is 8.0 MB and the growth stops being quadratic.
* The replay matches everywhere except `export/`, and `export/` is the bundle. A
  bundle cannot carry its own refresh commit, and until now the ones that appeared
  to were lying about it by re-embedding older snapshots.
* One commit, `40cc5b6` (`export: format-patch bundles of both branches`), drops out
  of the bundle entirely because its whole change was inside `export/` and
  `format-patch` skips commits whose filtered diff is empty. Its subject is still in
  the branch history; its content is the directory the bundle is stored in.

The overlay bundle is unaffected and remains independent: it is verified by applying
it to a fresh clone of `helium-chromium` at `e90dedf8`, never through this one.

## 3. Upstream devutils

Run from `helium-chromium/`:

| command | result |
| --- | --- |
| `python3 devutils/lint.py` | exit 0 — 11 checks, all `[OK]` (`docs/logs/lint.log`) |
| `python3 devutils/check_patch_files.py` | exit 0 (`docs/logs/check_patch_files.log`) |
| `python3 devutils/validate_config.py` | exit 0 (`docs/logs/validate_config.log`) |
| `python3 utils/mount.py mount --symlink <tree>` | `INFO: Mounted 365 files from .../helium-chromium/chromium` |

`lint.py` includes `a_all_patches_in_series_exist`, `a_all_patches_in_tree_are_in_series`,
`c_all_new_files_have_license_header`, `c_all_new_headers_have_correct_guard` and
`d_no_patch_touches_source_files` — i.e. the thirteen new patches and the mounted
sources are consistent with the series and with upstream's file rules. Fresh
outputs are in `docs/logs/{lint,check_patch_files,validate_config}.log`.

## 4. Compile check of the new C++

No Chromium build exists here (see below), so `tools/syntax_check.py` runs
`g++ -fsyntax-only -std=c++2b -fpermissive -Wno-changes-meaning` for each new
file against the **real** Chromium 159 headers in the tree, with
`//third_party/skia`, `//base`, dbus headers and generated buildflag/mojom stubs
on the include path (the stubs are produced by `tools/mkshim.py` from the
in-tree `.gni`/`.mojom` definitions, not invented; this session extended it to
also answer `*.mojom-shared.h` / `*.mojom-forward.h` and to wrap `.mojom.h`
through the shared stub so definitions are not emitted twice). Log:
`docs/logs/syntax_check.log`.

```
OK   cutefish_desktop.cc
OK   cutefish_settings.cc
OK   cutefish_palette.cc
OK   cutefish_glyphs.cc
OK   cutefish_nav_button_provider.cc
OK   cutefish_window_frame_provider.cc
OK   cutefish_chrome_color_mixer.cc
OK   cutefish_metrics.cc
OK   tab_style.cc                 (patched file, from the tree)
OK   chrome_paths_linux.cc        (patched file, from the tree)
OK   tab_strip_onpaint_probe.cc   (see below)
RESULT: all files pass
```

The two `-fpermissive -Wno-changes-meaning` flags downgrade two GCC-only
rejections in upstream headers (`DEFINE_VIEW_BUILDER` specialisations in
`ui/views/metadata/view_factory.h`, `-Wchanges-meaning`), not errors in our code.

`chrome/browser/ui/views/tabs/tab_strip.cc` cannot be fed to `g++` outside a
build: its include graph reaches generated `*.mojom.h` and `*.pb.h` headers
(and protobuf message classes) that only exist after `gn gen` + the bindings
step. The method added there is therefore mirrored statement-for-statement in
`tools/cutefish/tab_strip_onpaint_probe.cc`, compiled against the real
`cc/paint/paint_flags.h`, `ui/gfx/canvas.h`, `ui/gfx/geometry/insets.h`,
`chrome/browser/ui/layout_constants.h` and `ui/cutefish/*` headers, with
`Tab`/`TabContainer` declared with the signatures read out of
`tab_container.h` and `views/view.h`. That compiles; the patch's hunk in
`tab_strip.cc` itself is verified by `quilt push -a` and by `gn gen`/`gn check`
(headers and deps exist). The same probe verifies the `window_tab_bar_track`
paint path added by the tab-strip patch.

This proves the code parses and that every Chromium/Skia symbol it names exists
with the signature used. Four real API errors were found this way in earlier
sessions and fixed: `base::Environment::GetVar()` needing a
`std::array<base::cstring_view, 3>`, `dbus::MessageWriter::AppendString()`
instead of `WriteString()`, `SkRRect::inset()` instead of the non-existent
`makeInset()`, and the removal of `cc::PaintFlags::setMaskFilter()` in 159 — the
caption-button shadow now goes through `cc::BlurPaintFilter`, following
`fe_gaussian_blur.cc:85`.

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
| shell scripts | `bash -n` on all package/cutefish, `.github/scripts` and `scripts` `.sh` files | all OK (`docs/logs/packaging-assets.log`) |
| icon SVG | `xml.etree.ElementTree.parse(helium-cutefish.svg)` | well-formed, `viewBox="0 0 64 64"`, pure vector (5.4 KB, no `<image>`) |
| icon generation | `python3 package/cutefish/make_icons.py` | rasteriser `rsvg-convert` (librsvg 2.52.5); all 10 PNGs (16–512) written at the right dimensions, RGBA; 512 px and a 4× contact sheet of 16–64 px inspected visually — fish, fins, balloon and continuous-corner plate are crisp |
| spec | reviewed against `package/helium-bin.spec` | not built — `debbuild`/`rpmbuild` are not installed here |
| AppImage | recipe reviewed against `scripts/package.sh` | not built — `appimagetool` is not installed here; `package-cutefish.sh` now writes the AppImage into `build/release/` instead of the current directory |

## 7. GN audit (pinned `gn`)

The Chromium 159 DEPS pin `gn` at `git_revision:4df39f484f1f49f5c7f6264adc88d27811cb7b00`;
that exact binary (version 2616) was fetched from CIPD (the newer 2677 was
rejected by the tree) and run against the fully patched tree. Log:
`docs/logs/gn-audit.log`.

| check | result |
| --- | --- |
| `gn gen out/gncheck --fail-on-unused-args` with `flags.gn` + `flags.linux.gn` + `target_cpu="x64"` + `chrome_pgo_phase=0` | `Done. Made 37058 targets from 5103 files`, exit 0 |
| `gn check out/gncheck //ui/cutefish:* //ui/linux:* //chrome/common:* //chrome/browser/ui/color:*` | `Header dependency check OK`, exit 0 |
| `gn check out/gncheck //chrome/browser/ui/tabs:* //ui/views:views` | exit 1 with 4 errors, all in upstream Helium files (`pinned_tab_codec.cc:15`, `tab_strip_model.cc:50/51/87`); zero mention cutefish; `gn check` is not part of CI |
| `enable_nacl=false` | not accepted: NaCl is gone from Chromium 159 and `gn gen --fail-on-unused-args` reports `The variable "enable_nacl" was set as a build argument but never appeared in a declare_args() block` — so it is not set |
| `symbol_level=0` | set in `flags.linux.gn` (overrides `symbol_level=1` in `flags.gn`); accepted by `gn gen` |

Sandbox caveat: three stamp files the tarball omits (`build/config/gclient_args.gni`,
`third_party/rust-toolchain/VERSION`, `third_party/llvm-build/Release+Asserts/cr_build_revision`)
were synthesised in the throwaway tree only, and `use_sysroot = false` was passed
because the sysroot is not downloaded here. None of that is in the repo; CI's
real checkout supplies them.

## 8. GitHub Actions workflow validation

| check | tool | result |
| --- | --- | --- |
| syntax/expressions/shell in every workflow, including `publish-cutefish.yml` and the modified `deb-repo.yml` | actionlint 1.7.7 with shellcheck 0.10.0 on inline `run` blocks | exit 0, no findings (`docs/logs/workflows-validation.log`) |
| YAML parse of every `.github/**/*.yml` + per-step checks (local action paths exist, `needs` resolve, composite `run` steps have `shell`) | PyYAML 6.0.3 | PASS, 15 files (`docs/logs/workflows-validation.log`) |
| `shellcheck -S info` on every shell script this edition owns or ships — `.github/scripts`, `package/cutefish`, `tools/cutefish` | shellcheck 0.10.0 | 14 files: **11 exit 0**, 3 report notes, all explained in `docs/logs/workflows-validation.log` |
| `bash -n` on every touched shell script | bash | exit 0 |

The three that do not exit 0 are not new failures being waved through:
`.github/scripts/build.sh` is upstream's container script and sources the absolute
path `/repo/scripts/shared.sh`, which only exists inside the build image, so its
seven `_variable referenced but not assigned` notes are an artifact of checking it
outside that image (`-x` gives the same count); `package/cutefish/package-cutefish.sh`
splits `_strip_cmd` on purpose, because it is either `eu-strip` or
`strip --strip-unneeded`, exactly as upstream's `scripts/package.sh:67` does; and
`package/cutefish/install-cutefish.sh` uses four `command -v X && run_it || :`
tails, where the thing shellcheck warns could run "when A is true" is a no-op `:`.
Two genuine quoting slips found on the way were fixed in the same push —
`render_session.sh:57` and `docker-package-cutefish.sh:35`. An earlier version of
this table claimed exit 0 for all 18 files, upstream's `scripts/` tree included.
That result does not reproduce with the same tool at the same severity, and the
cause is not worth guessing at; what matters is how these numbers were taken —
shellcheck's own status read straight after each file, with no command between it
and `$?`.

The build and package workflows have since executed on GitHub (section 9). The
release publisher is tested in section 10.

## 9. The real build: release 0.23.4.1-cutefish

Run [51081536899](https://github.com/mockifylab/helium-cutefish/actions/runs/51081536899)
on the `cutefish-edition` branch: `resolve` → `prep` → `build_part_01…03` →
`package` (job ids 157727677394, 157727805896, 157741180595, 157982855287,
158188441491, 158217640727). Two faults in the pipeline itself had to be fixed
first, both recorded in the commits before this one:

| fault | fix | commit |
| --- | --- | --- |
| the `docker-image-*` artifact expired before the later build parts needed it, failing the run at +26 h with "Artifact not found for name: docker-image-x86_64" | `retention-days: 90` on that upload | `4ca99df` |
| the build-cache tar was packed with GNU tar defaults, so siso could not reuse it and every part rebuilt from scratch | `tar --format=pax` | `3a10ab6` |

Artefact checks after upload, all against the published files:

| check | result |
| --- | --- |
| `unzip -t` on each of the three CI artifact zips | exit 0 |
| `dpkg-deb -I` on `helium-cutefish-bin_0.23.4.1-1_amd64.deb` | parses: package `helium-cutefish-bin` 0.23.4.1-1, amd64, Installed-Size 420492 |
| `unsquashfs -s` on the AppImage | `Found a valid SQUASHFS 4:0 superblock`, zstd, block size 131072, 345 inodes, fs size 171,135,871 B |
| `APPIMAGE_EXTRACT_AND_RUN=1 …AppImage --version` | `Helium 0.23.4.1 (Chromium 159.0.8154.112)`, exit 0 |
| ranged GET on every release asset | HTTP 206, sizes match `helium-cutefish-0.23.4.1-checksums.sha256` |
| payload layout | `AppRun`, `com.cutefish.helium.desktop`, `helium-cutefish.png`, `/opt/helium-cutefish/{helium,helium-cutefish-wrapper,apparmor.cfg,com.cutefish.helium.metainfo.xml}` |

Runtime checks on the released binary, in the headless session described in
`RENDERING.md`:

| check | result |
| --- | --- |
| `dbus-monitor` during startup with `XDG_CURRENT_DESKTOP=Cutefish` | `NameHasOwner`, `GetNameOwner`, then `org.freedesktop.DBus.Properties.GetAll` on `org.cutefish.Services` |
| `grep -E "libgtk\|libqt" /proc/<pid>/maps` | no matches — the fallback/Cutefish Linux UI is the active toolkit, not GTK |
| startup dark mode from the served property | applied (window mean brightness 37 dark vs 234 light) |
| live `PropertiesChanged` repaint | worked twice (1,474,300 px changed), did not work in 3 of 4 later flips — see `LIMITATIONS.md` 18 |
| profile isolation | crashpad runs with `--database=/root/.config/helium-cutefish/Crash Reports` |
| tab strip A/B, same binary, `GNOME` vs `Cutefish` | 127,729 differing pixels in the top 132 px |
| caption controls / rounded frame | **not ours** — `LIMITATIONS.md` 17 |

Publishing the release also fired the inherited `Update deb repo` workflow,
which failed (runs 51274242587, 51274242548): this fork has no
`GPG_PRIVATE_KEY`/`GPG_PASSPHRASE` secrets. Not a regression in the build. That
workflow now detects the missing secret and ends with a notice instead (section 8),
so releasing no longer produces a red cross; no apt repository is published.

## 10. The release publisher

`.github/workflows/publish-cutefish.yml` + `.github/scripts/publish-cutefish.sh`
turn a finished build into a release. They were run here, against the real build
run 51081536899, in dry-run mode — every step except creating anything
(`docs/logs/publish-cutefish-dry-run.log`):

| step | what happened |
| --- | --- |
| resolve | run 2 / `51081536899`, `.path` = `.github/workflows/build-cutefish.yml`, `completed / success`, `cutefish-edition @ 3a10ab69` |
| artifact filter | took 3 of the run's 5 artifacts: the `helium-cutefish-*` ones; skipped `build-cache-x86_64` (5,308,347,372 B) and `docker-image-x86_64` (661,027,664 B) |
| version | `0.23.4.1`, read out of the artifact names |
| download + hash | 422 MB into `dist/`, then `sha256sum` |
| tag choice | `0.23.4.1-cutefish` already has a release → picked `0.23.4.1-cutefish-b2`; nothing existing is touched |
| target guard | `cutefish-edition...3a10ab69` = `behind` → allowed (an off-branch commit would be refused) |
| result | exit 0, and no release, tag or asset was created |

The hashes it computed are also a check on the release that is already published,
because GitHub reports a digest for every asset:

| file | computed here | `assets[].digest` on release `0.23.4.1-cutefish` |
| --- | --- | --- |
| AppImage | `4005c2b0cbbba763bb8b250b462c251bc50ae0b29661bc4ff16a45edb57bdbd3` | same |
| .deb | `5f9fb610a3aff629926dc3c3f4b69845ef47f581e7edddf516fd66ce47854836` | same |
| tar.xz | `b0a5d308b92e7d6059c55be43b83db645d36e2f241e2a11722897fb5c10228a8` | same |

Two refusals, both from `docs/logs/publish-cutefish-refusals.log`:

| input | output |
| --- | --- |
| run `51274242587` (an `Update deb repo` run that failed) | `::error::run 51274242587 belongs to '.github/workflows/deb-repo.yml', not .github/workflows/build-cutefish.yml`, exit 1 |
| run `51499650624` (the build still going at the time) | `::error::run 51499650624 is in_progress/none; only successful builds are published`, exit 1 |

So the guard against publishing anything but a successful build of this pipeline
works, the download/hash/tag/notes path works, and the create path is the only
part that has not run — it will be exercised by the first build this publishes.

The same dry run was then executed **on GitHub**, not just on this machine.
`Publish Cutefish Edition release`, run
[51520176239](https://github.com/mockifylab/helium-cutefish/actions/runs/51520176239)
first, `workflow_dispatch` with `run_id=51081536899` and `dry_run=true`, completed /
success in 26 s on `ubuntu-26.04`: the same three artifacts, the same sizes and the
same three sha256 values as the local run, tag `0.23.4.1-cutefish-b2`, nothing
created. That proved the workflow's `actions: read` / `contents: write` permissions
are enough to pull another run's artifacts.

After the changelog and screenshot sections landed, the identical dispatch was run
again — [51527640517](https://github.com/mockifylab/helium-cutefish/actions/runs/51527640517)
on `c36231c`, job 159246114814, completed / success, `docs/logs/publish-cutefish-ci-dryrun.log`
— so the new code is known to work on a runner and not only on this machine. It
printed `##[group]Changes since the previous release` with
`candidate 0.23.4.1-cutefish @ 3a10ab6 vs this build: identical (+0)` and the
`screenshots in the tree` group with the six images that exist at `3a10ab69`, then
`dry run: would create release 0.23.4.1-cutefish-b2 …`. Afterwards: two releases
(`0.23.4.1-cutefish`, `cutefish-ui-preview`), two tags, and
`GET /releases/tags/0.23.4.1-cutefish-b2` still 404.

Upstream releases through `imputnet/immutable-release@v1`, which requires
"release immutability" to be enabled on the repository (it is off here: release
`0.23.4.1-cutefish` reports `immutable: false`). The script borrows that action's
guarantees it can enforce without the setting — draft first, publish, then compare
the published asset digests against the downloaded bytes and refuse if they differ,
and only then take `latest`, leaving it alone if a release of a newer commit
already holds it — and reports the missing lock as a warning.

### What the notes say

The notes are generated from what the job measured, not typed: the run link, the
platform and overlay SHAs, a **Changes since `<previous tag>`** list for both
repositories (compare API, merge commits dropped, capped at 40), the
`docs/screenshots/*.png` files that exist at the commit that was built, a table of
files with sizes and hashes, install commands, and a short description. Screenshots
are linked from `raw.githubusercontent.com` at that commit and the notes state that
the workflow does not re-render them.

Two things to know about that, both from the run above:

* The previous release is picked by **ancestry**, so `0.23.4.1-cutefish` at
  `3a10ab69` was refused as a candidate for a build of `3a10ab69` — `compare`
  reported `identical`, and the release already published from that commit is not
  "previous" to itself. The section then says so instead of inventing a diff.
* The screenshot list is per commit. Six images at `3a10ab69`, because
  `10`–`14` were committed later; eleven at `4b12c1a`. Not a bug — an older release
  must not advertise images that did not exist when it was built.

`docs/logs/publish-cutefish-notes-preview.log` replays those two code paths against
`4b12c1a` (the commit compiling now as run `51499650624`), with the commands and the
jq programs the script itself uses: candidate `0.23.4.1-cutefish @ 3a10ab6 vs this
build: ahead (+4)`, four `helium-cutefish` commits, two `helium-chromium` commits
(`9b00bd1`, `54fdfe6`), eleven screenshots. A failed compare now prints a
`::warning::` rather than degrading to "no changes".

### Editing a published body by hand

`gh api -X PATCH … -f body=@file` does **not** read the file — it sends the literal
21-character string `@file`, which is what briefly replaced this release's notes.
`--input` with a JSON object built by `jq -Rs '{body:.}'` is the form that works,
and reading the body back and `cmp`-ing it is how the fix was confirmed (one
trailing newline added by GitHub, everything else byte-identical).

## 11. What was **not** tested

- **Not built locally.** A Chromium build needs ~11 GiB of sources (measured)
  plus an `out/Default` far beyond the 16 GiB free here, and 7.5 GiB of RAM with
  no swap is below what linking needs. The binaries in section 9 come from CI,
  and every runtime statement below is about those, not about a local build.
- **arm64 has never been built.** The workflow takes `arch: arm64` or `both`; the
  release ran x86_64 only.
- **No `.rpm`.** `rpmbuild` is not installed here and the pipeline does not call
  it, although `package/cutefish/helium-cutefish-bin.spec` is written for it.
- No `views_tests`, `browser_tests`, `color_tests`, no `--gui`/pixel tests, no
  DevTools or extension smoke test. The runtime evidence in section 9 is
  screenshots, D-Bus traces and process maps — not Chromium's test suites.
- `gn format` was not run; the GN audit in section 7 used the pinned `gn` with
  the sandbox caveats listed there (synthetic stamp files, `use_sysroot=false`),
  so CI's own `gn gen` is still the authoritative check.
- No real Cutefish session: `cutefish-toolkit`, `cutefish-compositor` and
  `xdg-desktop-portal-cutefish` were read as sources, not run. The D-Bus client
  path was exercised against `tools/cutefish/cf_appearance.py`, a stand-in that
  serves the same names and types — never against `cutefish-services` itself, and
  never over Wayland (all captures are X11).
- Privacy/uBlock/extensions/DRM/Widevine/printing: unchanged by this fork (no
  patch touches them), but not re-verified against the released binary beyond
  launching it.
- No memory-leak or performance measurement.
- **The release publisher has never created a release.** It ran end to end in
  dry-run mode against the completed build (section 10); the create/publish/verify
  path is untested until the next build publishes itself. The `workflow_run`
  trigger also only exists once this file is on the default branch, so run 3
  (51499650624) is the first it can fire on.
