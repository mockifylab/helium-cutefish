# Helium — Cutefish Edition

A downstream build of the [Helium Browser](https://github.com/imputnet/helium)
for Linux whose interface is rebuilt on
[Cutefish OS](https://github.com/CutefishOS)'s own design tokens: continuous
corners, the toolkit's colour ramps, its caption-button geometry, its WebUI
radii. Real Chromium, real Helium, patched at source.

Not a theme. Not an extension. Not a CSS skin over the default toolkit.

| | |
| --- | --- |
| Engine | Helium **0.23.4.1** · Chromium **159.0.8154.112** |
| Branch | `cutefish-edition` (this repo + `helium-chromium`) |
| Latest release | [0.23.4.1-cutefish-b2](https://github.com/mockifylab/helium-cutefish/releases/tag/0.23.4.1-cutefish-b2) |
| Cloud build | `.github/workflows/build-cutefish.yml`, ~12 h on GitHub-hosted runners |
| Upstream | [imputnet/helium-linux](https://github.com/imputnet/helium-linux) — rebased per [`docs/UPSTREAM.md`](docs/UPSTREAM.md) |

## What it looks like

Light and dark, from the binaries of the latest release
(`0.23.4.1-cutefish-b2`) — not mock-ups. They show the leading-edge caption plates
and the rounded frame. They predate two fixes now in `cutefish-edition`: the black
band that painted behind those plates, and the vertical tab strip's transparent
colours. Both are measured in [`docs/LIMITATIONS.md`](docs/LIMITATIONS.md) 25 and
26 and are waiting on the next build, so the captures below still show them.
[`docs/RENDERING.md`](docs/RENDERING.md) states exactly how each image was
produced and what is *not* proven by them.

<table>
  <tr>
    <th>light session</th>
    <th>dark session</th>
  </tr>
  <tr>
    <td><img src="docs/screenshots/10-window-light.png" alt="Cutefish Edition window in light mode, three tabs open"></td>
    <td><img src="docs/screenshots/11-window-dark.png" alt="Cutefish Edition window in dark mode, three tabs open"></td>
  </tr>
  <tr>
    <th>WebUI (`helium://settings`), light</th>
    <th>WebUI, dark</th>
  </tr>
  <tr>
    <td><img src="docs/screenshots/12-webui-light.png" alt="Helium settings page rendered in light mode by this edition"></td>
    <td><img src="docs/screenshots/13-webui-dark.png" alt="Helium settings page rendered in dark mode by this edition"></td>
  </tr>
</table>

The tab strip is the clearest visible difference. Same binary, same page, same
window geometry — the only change is the desktop environment, i.e. whether
`cutefish::IsCutefishDesktop()` opens the gates:

![tab strip, GNOME session above and Cutefish session below](docs/screenshots/14-tabstrip-ab.png)

## Why this exists

Cutefish OS ships its own desktop toolkit with a look that no Chromium-based
browser follows: continuous (squircle) corners instead of fixed radii, HSV-value
ramps instead of alpha blends, one pill-shaped track behind a whole row of tabs,
caption controls on the *leading* edge in close → minimise → maximise order. On a
Cutefish desktop every other browser still paints itself with GTK or with
Chromium's default Views art, so it looks imported.

The usual ways to fix that do not fix it:

| approach | why it was rejected |
| --- | --- |
| a Chromium theme | themes change colours only; geometry, corner shapes and the tab strip are painted in C++ |
| an extension / userstyles | cannot reach the frame, the caption buttons or the tab strip at all |
| GTK/Qt theming | the toolkit Chromium talks to is not Cutefish's; the result is a browser that matches the *fallback* theme |
| a wrapper / re-brand | ships someone else's UI decisions |

So this edition does it where the pixels are actually produced: in Chromium's
Views layer, behind a desktop check.

## How it is built

Two repositories, one branch name:

- **`mockifylab/helium-cutefish`** (this repo) — packaging, desktop integration,
  the cloud pipeline, the docs. Fork of `imputnet/helium-linux`.
- **`mockifylab/helium`** — the Chromium overlay, as the `helium-chromium`
  submodule. Fork of `imputnet/helium`.

`.gitmodules` deliberately still names `imputnet/helium`, so the branch rebases
cleanly. CI rewrites it to `https://github.com/<owner>/helium.git`
(`.github/actions/submodule-cutefish`), which is why both forks must live under
one owner — and why a local clone needs the same override before it can fetch
this edition's submodule.

Inside `helium-chromium`, the edition is an **overlay, never an upstream edit**:

```
chromium/ui/cutefish/                             13 files: the toolkit bridge
  cutefish_desktop          IsCutefishDesktop() — the single gate
  cutefish_palette          radii 8/10/12/14, spacings 6/9/12, 9 pt font, HSV ramps
  cutefish_settings         appearance state + org.cutefish.Services D-Bus client
  cutefish_glyphs           close/minimise/maximise as SkPaths
  cutefish_nav_button_provider   caption art
  cutefish_window_frame_provider window radius, insets, shadow
chromium/ui/views/layout/cutefish_metrics.*       Chromium shape token -> Cutefish radius
chromium/chrome/browser/ui/color/cutefish_chrome_color_mixer.*
chromium/chrome/browser/ui/views/toolbar/cutefish_toolbar_plate.*  top-bar button plates

patches/cutefish/                                 13 quilt patches, appended last
  linux/desktop-theme        register the fallback ui as a theme, select it first
  linux/window-frame         SetColorScheme/SetAccentColor, nav + frame providers
  linux/desktop-appearance   StartWatching() once the LinuxUi exists
  linux/native-frame-theme   open the frame-view gate so those providers mount
  linux/profile-directory    ~/.config/helium-cutefish on a Cutefish session
  ui/chrome-colors           insert the mixer between Helium's and native's
  ui/layout-metrics          hook the corner-radius mapping into LayoutProvider
  ui/tab-strip               pill radii + the one-piece track behind the tab row
  ui/toolbar-plates          flat opaque plates under every top-bar control
  ui/top-bar-geometry        the 44 px unified bar, the 540/280 px pill
  ui/webui-tokens            cr_button 8->10, cr_dialog 8->14, cr_toast 8->10, ...
  core/edition-version       HELIUM_PRODUCT_VERSION from the platform version.txt
  core/low-memory-defaults   15 min discard, 100 MiB cache, 8/14 renderer cap
```

`patches/series` ends with those thirteen lines, after all **461 upstream patches**
(474 total). Nothing upstream is interleaved or rewritten, so
`devutils/check_patch_files.py` still passes and a rebase is a normal quilt
refresh. Whole new files are mounted by `utils/mount.py`; the quilt patches only
add hook sites.

### The cloud pipeline

Pushing `cutefish-edition` runs `Build Cutefish Edition` on GitHub-hosted
runners — no self-hosted machine, and the only GN arg this fork sets that
upstream does not is `symbol_level=0` in `flags.linux.gn`, because a runner's
disk cannot hold an official build's debug data:

```
resolve            pick arch (x86_64 / arm64 / both)
  └─ prep          build the Debian trixie builder image, upload it (retained 90 d)
      └─ build_part_01 … build_part_10
      │    each part is a fresh ≤5 h job that resumes the siso build from a
      │    build-cache artifact (tar --format=pax, so siso can reuse the mtime/
      │    inode metadata) and re-uploads it
      └─ package   package/cutefish/package-cutefish.sh
                   → AppImage, .deb (MAKE_DEB=1), tar.xz, one artifact each

publish            .github/workflows/publish-cutefish.yml, started by the
                   finished build: downloads the three artifacts, hashes them,
                   writes helium-cutefish-<ver>-checksums.sha256 and creates the
                   release, marked latest
```

The packager itself does not emit checksums — `sha256sum` runs in the publish job,
over the bytes that actually arrived, which is also where the release notes' table
comes from. A release tag is never moved or overwritten: the first build of a
version gets `<ver>-cutefish`, the next `<ver>-cutefish-b2`, and so on, each marked
latest, so `releases/latest` is the newest build while every older build stays
downloadable. `Publish Cutefish Edition release` can also be run by hand against
any completed build run (it takes a `run_id`, and a `dry_run` that resolves and
verifies without creating anything).

The binaries in the latest release, `0.23.4.1-cutefish-b2`, came from
[run 51499650624](https://github.com/mockifylab/helium-cutefish/actions/runs/51499650624):
`Select architectures`, `Prepare resources`, two of the ten chained ninja jobs
(`build_part_01`–`02` ran, `03`…`10` were skipped) and the packaging job, ~9 h 58 m,
all green. It is the first build carrying the ninth overlay patch, the one that
mounts the caption and frame providers.

The binaries in release `0.23.4.1-cutefish` came from
[run 51081536899](https://github.com/mockifylab/helium-cutefish/actions/runs/51081536899):
`resolve`, `prep`, three of the ten chained ninja jobs (`build_part_01`…`03` ran,
`04`…`10` were skipped) and the packaging job, ~11 h 43 m, all
green. That build predates the publisher, so its release notes were written by hand
over the same three artifacts — which is also why that release carries commits the
build does not.

Neither release was created by CI. The publisher runs when a build succeeds, but this
repository's default workflow token permission is read-only, so its write step fails
with `HTTP 403: Resource not accessible by integration`; both releases were made by
running `.github/scripts/publish-cutefish.sh` with a personal token. What is measured,
including the two runs that failed and what the first real run revealed about the
script, is in [docs/logs/publish-cutefish-b2.log](docs/logs/publish-cutefish-b2.log)
and `docs/LIMITATIONS.md` 24.

`[skip ci]` matters here. There is no `concurrency` group on this workflow, so any
push to `cutefish-edition` whose **tip commit** lacks the marker starts another
~12-hour chain; GitHub reads the marker from the last commit of a push, not from the
ones below it.

### Release artefacts

From [0.23.4.1-cutefish-b2](https://github.com/mockifylab/helium-cutefish/releases/tag/0.23.4.1-cutefish-b2),
the latest release. Every hash below is `sha256sum` of the downloaded file and matches
the digest GitHub serves for that asset; all four answer a ranged GET with HTTP 206;
`dpkg-deb -I` parses the .deb (346 entries), `tar -tJf` lists the tarball (332
entries), `unsquashfs -s -o 944632` reads the AppImage's zstd squashfs (345 inodes),
and the extracted binary from both the AppImage and the tarball prints
`Helium 0.23.4.1 (Chromium 159.0.8154.112)`:

| file | bytes | sha256 |
| --- | --- | --- |
| `helium-cutefish-0.23.4.1-x86_64.AppImage` | 172,079,608 | `bfdb6cc8d444002fa7e75126a35ba6b993ab592723ba626c89dc5c9d735bf2ec` |
| `helium-cutefish-bin_0.23.4.1-1_amd64.deb` | 137,464,908 | `e5cb148c7be32e989bd999a57c97174ef65b94c0680e1b1d393ea9d516798e5c` |
| `helium-cutefish-0.23.4.1-x86_64_linux.tar.xz` | 132,436,012 | `4f24638114a9988b76912473ec4a3eb663f401e6cc606c6d925ec9e3f7013f3e` |
| `helium-cutefish-0.23.4.1-checksums.sha256` | 325 | `32b266dadac1d17a74c955730e593eb129291b8e1837d489d9b3701b3c93f943` |

From the previous release,
[0.23.4.1-cutefish](https://github.com/mockifylab/helium-cutefish/releases/tag/0.23.4.1-cutefish),
same checks, run when it was published (its AppImage also passed `unzip -t`):

| file | bytes | sha256 |
| --- | --- | --- |
| `helium-cutefish-0.23.4.1-x86_64.AppImage` | 172,083,704 | `4005c2b0cbbba763bb8b250b462c251bc50ae0b29661bc4ff16a45edb57bdbd3` |
| `helium-cutefish-bin_0.23.4.1-1_amd64.deb` | 137,503,936 | `5f9fb610a3aff629926dc3c3f4b69845ef47f581e7edddf516fd66ce47854836` |
| `helium-cutefish-0.23.4.1-x86_64_linux.tar.xz` | 132,476,012 | `b0a5d308b92e7d6059c55be43b83db645d36e2f241e2a11722897fb5c10228a8` |
| `helium-cutefish-0.23.4.1-checksums.sha256` | 325 | — |

`Helium 0.23.4.1 (Chromium 159.0.8154.112)` is what both builds' binaries report.
Artefacts are **unsigned** — no `.asc`, no `.zsync`, no GPG key — because this
fork has no signing key. Upstream's key and deb repository belong to imput and
are not reused here.

## Install

AppImage, no system changes:

```sh
chmod +x helium-cutefish-0.23.4.1-x86_64.AppImage
./helium-cutefish-0.23.4.1-x86_64.AppImage
```

(Where FUSE is unavailable — containers, most sandboxes — use
`APPIMAGE_EXTRACT_AND_RUN=1 ./helium-cutefish-0.23.4.1-x86_64.AppImage`, which is
how it was verified here.)

`.deb` on Debian/Ubuntu amd64:

```sh
sudo apt install ./helium-cutefish-bin_0.23.4.1-1_amd64.deb
```

tarball into a prefix, using the installer from this repo (it records a manifest,
so `uninstall` removes exactly what it wrote):

```sh
git clone https://github.com/mockifylab/helium-cutefish.git
cd helium-cutefish && git checkout cutefish-edition
./package/cutefish/install-cutefish.sh install /path/to/helium-cutefish-0.23.4.1-x86_64_linux.tar.xz
# PREFIX="$HOME/.local" for a user install; PREFIX=/usr/local by default
```

The edition is coinstallable with stock Helium: package `helium-cutefish-bin`,
launcher `/usr/bin/helium-cutefish`, prefix `/opt/helium-cutefish`, app id
`com.cutefish.helium`, and — on a Cutefish session — its own profile at
`~/.config/helium-cutefish`. What the launcher and the dock show is the plain
name **Helium** (`Name=` in `com.cutefish.helium.desktop`, and the AppImage and
.deb metadata), with the native squircle icon at
`package/cutefish/icons/hicolor/` (16 through 512 px plus a scalable SVG, and the
AppImage's `.DirIcon`); coinstallability rests on the file id, the binary name and
the prefix, not on the display name. Details in
[`package/cutefish/README.md`](package/cutefish/README.md).

To see the Cutefish interface, launch from a Cutefish session
(`XDG_CURRENT_DESKTOP`/`DESKTOP_SESSION`/`XDG_SESSION_DESKTOP` containing
`cutefish`). Anywhere else it is byte-for-byte Helium's own UI.

## Build it yourself

```sh
git clone --recurse-submodules https://github.com/mockifylab/helium-cutefish.git
cd helium-cutefish && git checkout cutefish-edition
# the submodule must come from this fork, not from imputnet:
git submodule set-url helium-chromium https://github.com/mockifylab/helium.git
git submodule update --init --recursive
./scripts/docker-build.sh          # builder image + scripts/build.sh inside it
./package/cutefish/docker-package-cutefish.sh
```

Requirements, the two CI faults that had to be fixed, and the local dev loop
(`quilt push/pop`, `utils/mount.py`, `tools/validate_series.sh`) are in
[`docs/BUILDING.md`](docs/BUILDING.md). A fresh clone needs
`GIT_COMMITTER_NAME`/`GIT_COMMITTER_EMAIL` set before `git am`.

## Documentation

| | |
| --- | --- |
| [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) | reconnaissance, the three approaches compared, the chosen architecture |
| [`docs/CUTEFISH-UI.md`](docs/CUTEFISH-UI.md) | the code: every file, every patch, the isolation rules |
| [`docs/BUILDING.md`](docs/BUILDING.md) | build, CI, dev loop, packaging, install, removal |
| [`docs/RENDERING.md`](docs/RENDERING.md) | how the screenshots above were made, and their caveats |
| [`docs/TESTING.md`](docs/TESTING.md) | what was run and passed, with exit codes and logs |
| [`docs/LIMITATIONS.md`](docs/LIMITATIONS.md) | what is missing, unverified, or deliberately out of scope |
| [`docs/UPSTREAM.md`](docs/UPSTREAM.md) | rebasing onto new Helium/Chromium releases, per-patch risk |

## Honesty about the current state

The build works and the interface renders, but this is not finished. The
open items that change what you will see:

- **The two interface defects in the captures are fixed in source, not in a
  binary.** `linux/native-frame-theme.patch` mounts the caption and frame providers
  and is already in `0.23.4.1-cutefish-b2`; what b2 does *not* have is the two
  follow-ups. `CutefishWindowFrameProvider::IsTopFrameTranslucent()` answered
  `!solid_frame_`, which told the desktop window tree host that the whole 44 DIP bar
  was non-opaque — that is the black band behind the caption plates
  ([`docs/LIMITATIONS.md`](docs/LIMITATIONS.md) 25) — and the colour mixer handed the
  vertical tab strip `SkColorSetA(track, 0)`, which is why its tabs and "+ New Tab"
  look transparent (26). The caption row's spacing went with 25: Chromium applies
  `GetInterNavButtonSpacing()` between the button *images*, each of which carries a
  transparent shadow band, so the plates were 18 DIPs apart inside a 14 DIP inset.
  All of it passes the local gates — `tools/cutefish/validate_series.sh` over the
  whole 474-patch series, `devutils/lint.py`, `check_patch_files.py`,
  `validate_config.py`, and `tools/cutefish/syntax_check.py` over every Cutefish
  `.cc` — and none of it has been rendered yet.
- **Live dark-mode repaint** was observed once through the D-Bus
  `PropertiesChanged` path with a stand-in service and did not repeat in three of
  four later flips; startup state works every time.
- **No compositor blur** — nothing in `ui/ozone` binds a blur protocol, so
  translucency is a flat tint.
- **Fonts, icon theme, arm64, .rpm** are not done; see the limitations list.
- **There is no apt repository.** `deb-repo.yml` (upstream's) needs
  `GPG_PRIVATE_KEY`/`GPG_PASSPHRASE` secrets this fork does not have, and
  `pubkey.asc` in the tree is upstream's key, not ours. It now detects that and
  ends with a notice instead of failing every release; set the two secrets and
  swap in the matching public key and the rest of the job runs unchanged.

## Credits

- [Helium](https://github.com/imputnet/helium) and
  [helium-linux](https://github.com/imputnet/helium-linux) by [imput](https://imput.net/) —
  the browser, the build system, and the patch workflow this fork follows.
- [CutefishOS](https://github.com/CutefishOS) — the toolkit whose design tokens
  this edition reads. Every radius, spacing, ramp and glyph is taken from the
  toolkit source, not guessed.
- [ungoogled-chromium-portablelinux](https://github.com/ungoogled-software/ungoogled-chromium-portablelinux),
  from which parts of the packaging lineage descend.
- [Depot](https://depot.dev/) for sponsoring upstream's runners.

## License

GPL-3.0 for everything original to Helium and to this edition —
see [LICENSE](LICENSE). Imported code keeps its original license
([LICENSE.ungoogled_chromium](LICENSE.ungoogled_chromium)). Upstream's
guidelines in `package/README.md` still apply: no `--no-sandbox` in shipped
launchers, no `is_cfi=false`, no re-branding of the engine.

Before contributing, read upstream's
[CONTRIBUTING.md](https://github.com/imputnet/helium/blob/main/CONTRIBUTING.md).
