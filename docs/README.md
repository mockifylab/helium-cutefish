# Helium — Cutefish Edition: documentation

A downstream edition of [Helium](https://github.com/imputnet/helium) for Linux
that rebuilds the browser's own interface on the Cutefish OS desktop toolkit's
design tokens: real Chromium, real Helium functionality, native Views styling —
not a theme, not an extension, not a CSS skin.

| document | what it is |
| --- | --- |
| [`ARCHITECTURE.md`](ARCHITECTURE.md) | verified reconnaissance report: upstream revisions, actual source architecture, relevant files, UI component mapping, the A/B/C approach comparison and the chosen architecture, cloud resources, download/storage/time, staged plan |
| [`CUTEFISH-UI.md`](CUTEFISH-UI.md) | the implementation: `//ui/cutefish`, the colour mixer, the metrics hook, what each of the thirteen patches does, the isolation rules |
| [`BUILDING.md`](BUILDING.md) | build (upstream procedure, unchanged), development loop, patch refresh, packaging, the `export/` bundles and how they are generated and checked, how a build becomes a release, install, removal |
| [`RENDERING.md`](RENDERING.md) | how the screenshots in `screenshots/` were produced, what was measured to prove they are this edition, what they do not show, and how `images/social-preview.png` is composed out of them |
| [`TESTING.md`](TESTING.md) | what was actually run and passed, with exit codes and logs in [`logs/`](logs/), and what could not be tested |
| [`UPSTREAM.md`](UPSTREAM.md) | how to rebase onto new Helium/Chromium releases, per-patch risk, the gate to run before merging |
| [`LIMITATIONS.md`](LIMITATIONS.md) | what is missing, unverified or deliberately out of scope |

Code lives in two places:

- `helium-chromium/chromium/` — whole files mounted into the tree
  (`ui/cutefish/`, `ui/views/layout/cutefish_metrics.*`,
  `chrome/browser/ui/color/cutefish_chrome_color_mixer.*`)
- `helium-chromium/patches/cutefish/` — thirteen quilt patches appended to
  `patches/series`, applied after all 461 upstream patches (474 total)

Packaging and desktop integration are in `../package/cutefish/`. The cloud
build pipeline is `.github/workflows/build-cutefish.yml` (see `BUILDING.md`).
`../tools/cutefish/` holds the scripts the verification runs used, including
`cf_appearance.py` + `render_session.sh`, which produced the screenshots, and
`make_social_preview.sh`, which composes `images/social-preview.png` from them.

Branch: `cutefish-edition` in both repositories. Baseline: Helium 0.23.4
(`e90dedf85ec38c4fdf6baf7374faedf627c8c736`), helium-linux 0.23.4.1
(`d55d89c9b21acbdddcf142ea32abcda4f83201dd`), Chromium 159.0.8154.112.

**The build has run.** Release
[`0.23.4.1-cutefish`](https://github.com/mockifylab/helium-cutefish/releases/tag/0.23.4.1-cutefish)
carries the AppImage, .deb and tarball built by run 51081536899, and the
screenshots in `screenshots/10`–`14` are renders of those binaries. What is
still not proven is listed in `LIMITATIONS.md` — chiefly that those binaries
never consult the Cutefish caption controls and frame provider
(`LIMITATIONS.md` 17). The ninth patch fixes that in source; run
[51499650624](https://github.com/mockifylab/helium-cutefish/actions/runs/51499650624)
is compiling it now, and the release publisher will publish it as its own
release when it finishes.
