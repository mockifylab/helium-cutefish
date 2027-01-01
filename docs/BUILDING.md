# Building, installing and removing the Cutefish Edition

The build procedure is upstream's, unchanged: this fork adds no GN args, no
dependencies and no build steps. Everything verified below comes from
`scripts/build.sh`, `scripts/shared.sh`, `scripts/docker-build.sh`,
`scripts/dev.sh`, `docker/build.Dockerfile` and `.github/` in this repository.

## What the build actually is

```
scripts/build.sh
  setup_environment      -> paths: build/src, build/download_cache, out/Default
  fetch_sources          -> helium-chromium/utils/downloads.py retrieve|unpack
                            (downloads.ini: chromium-<ver>-linux-<arch>.tar.zst,
                             deps.ini: onboarding, uBlock, search-engine data)
  apply_patches          -> utils/prune_binaries.py, utils/patches.py apply (quilt)
  apply_domsub           -> utils/domain_substitution.py
  helium_substitution    -> utils/name_substitution.py
  helium_apply_translations -> utils/i18n_apply.py
  helium_version         -> utils/helium_version.py  (writes chrome/VERSION)
  helium_resources       -> utils/generate_resources.py, utils/replace_resources.py
  fetch_pgo_profile      -> utils/pgo_profile.py --id linux-<arch>   (only with --pgo)
  write_gn_args          -> flags.gn + flags.linux.gn + target_cpu (+ PGO/sccache)
  gn_gen                 -> ./buildtools/linux64/gn gen out/Default --fail-on-unused-args
  build                  -> autoninja.py -C out/Default chrome chromedriver
```

`utils/mount.py mount --symlink` is what places `helium-chromium/chromium/**`
into the tree (inside the build, `utils/patches.py apply` already mounts the
overlay before applying the series); `patches/series` (470 patches, the last 9
being this edition) is what quilt applies.

GN args for Linux come from `flags.gn` + `flags.linux.gn`:
`is_official_build=true`, `is_debug=false`, `use_kerberos=false`,
`symbol_level=0` (overriding `symbol_level=1` from `flags.gn` so that objects and
links stay within a GitHub-hosted runner's disk), plus `target_cpu` and, when a
profile is present, `pgo_data_path` (or `chrome_pgo_phase = 0` when `--pgo` was
not given). `enable_nacl` is deliberately absent: NaCl was removed from
Chromium and `gn gen --fail-on-unused-args` rejects an unknown build argument.
The fork's flags were checked with the `gn` pinned by Chromium 159's DEPS
(`docs/logs/gn-audit.log`: `gn gen` succeeds, `gn check` clean for the cutefish
targets).

## Requirements

The verified dependency set is the builder image, `docker/build.Dockerfile`:
`debian:trixie-slim` plus bison, flex, gsettings-desktop-schemas-dev,
imagemagick, libasound2-dev, libavcodec/format/util-dev, libcap-dev,
libcups2-dev, libcurl4-openssl-dev, libdrm-dev, libegl1-mesa-dev, libelf-dev,
libevent-dev, libexif-dev, libflac-dev, libgbm-dev, libgcrypt20-dev,
libgl1-mesa-dev, libgles2-mesa-dev, libglew-dev, libglib2.0-dev, libglu1-mesa-dev,
libgtk-3-dev, libhunspell-dev, libjpeg-dev, libjs-jquery-flot, libjsoncpp-dev,
libkrb5-dev, liblcms2-dev, libminizip-dev, libmodpbase64-dev, libnspr4-dev,
libnss3-dev, libopenjp2-7-dev, libopus-dev, libpam0g-dev, libpci-dev,
libpipewire-0.3-dev, libpng-dev, libpulse-dev, libre2-dev, libsnappy-dev,
libspeechd-dev, libudev-dev, libusb-1.0-0-dev, libva-dev, libvpx-dev,
libwebp-dev, libx11-xcb-dev, libxcb-dri3-dev, libxshmfence-dev, libxslt1-dev,
libxss-dev, libxt-dev, libxtst-dev, mesa-common-dev, pkg-config,
python3-jinja2, python3-setuptools, python3-xcbgen, qtbase5-dev, uuid-dev,
valgrind, wdiff, xcb-proto, xfonts-base, xvfb, xz-utils, yasm, zstd,
git, python3-pillow, python3-requests, rsync, plus sccache 0.10.0.

Using the container is the recommended path because it pins all of that.

Resources (see `docs/ARCHITECTURE.md` for what was measured here):

- download ≈ 2.0 GiB (source tarball 1,929,624,410 B + deps)
- ≥ 30 GiB free disk for the tree (11 GiB measured) plus `out/Default`
- ≥ 16 GiB RAM for linking, more with `is_component_build=false`
- wall time: upstream budgets 10 × 5 h per arch in CI with sccache and a
  transferred build cache; on a 16-core desktop with a warm cache expect far less

## Build

```sh
git clone --recursive https://github.com/<owner>/helium-linux.git
cd helium-linux
git checkout cutefish-edition
git submodule update --init --recursive          # helium-chromium -> fe75f91

# containerised, the CI path:
./scripts/docker-build.sh                        # builds chromium-builder:trixie-slim, runs /repo/scripts/build.sh

# or on the host, if the packages above are installed:
./scripts/build.sh                               # no PGO
./scripts/build.sh --pgo                         # fetch the linux-x86_64 profile first
./scripts/build.sh -c                            # clone Chromium instead of using the tarball
```

Output: `build/src/out/Default/helium`.

### Development loop

`scripts/dev.sh` is the upstream workbench, and it is what this fork used:

```sh
source scripts/dev.sh
he setup            # tree, prune, gn args (component build), mount, quilt push -a --refresh
he mount            # re-link helium-chromium/chromium into build/src
he add <path>       # create a new source file in chromium/ with a license header
he build            # autoninja -k 0
he run              # out/Default/helium --user-data-dir=~/.config/net.imput.helium.dev
he push / he pop    # apply / unapply the whole series
he pull             # pop, fetch+rebase both repos, mount, push -a --refresh
he wt new <name>    # reflink worktree sharing the download cache and tree
```

`he pull` is the upstream-update path; `docs/UPSTREAM.md` is what to do with the
thirteen cutefish patches afterwards.

### Refreshing this edition's patches

The quilt environment used here (also set by `devutils/set_quilt_vars.sh`):

```sh
export QUILT_PATCHES=$PWD/helium-chromium/patches
export QUILT_SERIES=$QUILT_PATCHES/series
export QUILT_REFRESH_ARGS="-p ab --no-timestamps --no-index --strip-trailing-whitespace"
export QUILT_DIFF_ARGS="-p ab --no-timestamps --no-index"
export LC_ALL=C
alias quilt='quilt --quiltrc -'
cd build/src            # symlink to the Chromium tree
quilt push -a
quilt goto cutefish/ui/tab-strip.patch
# edit, then:
quilt refresh
```

Then validate before committing:

```sh
cd helium-chromium
python3 devutils/lint.py
python3 devutils/check_patch_files.py
python3 devutils/validate_patches.py -l ../build/src -v
```

## Package

```sh
./package/cutefish/package-cutefish.sh              # tarball + AppImage
MAKE_DEB=1 ./package/cutefish/package-cutefish.sh   # + .deb via debbuild
rpmbuild -bb package/cutefish/helium-cutefish-bin.spec   # .rpm

# the same packager in the CI's Debian trixie image (debbuild + appimagetool):
MAKE_DEB=1 ./package/cutefish/docker-package-cutefish.sh
```

## Cloud build (GitHub Actions)

`.github/workflows/build-cutefish.yml` builds on GitHub-hosted runners. It runs
the same ten-part, 5-hour-capped build chain as upstream (`build-steps.yml` is
not modified), then packages with `package/cutefish/package-cutefish.sh`
(`MAKE_DEB=1`) and uploads:

- `helium-cutefish-<ver>-<arch>-deb` → `helium-cutefish-bin_<ver>-1_<arch>.deb`
- `helium-cutefish-<ver>-<arch>-AppImage` → `helium-cutefish-<ver>-<arch>.AppImage`
- `helium-cutefish-<ver>-<arch>-linux` → `helium-cutefish-<ver>-<arch>_linux.tar.xz`

It triggers on a push to `cutefish-edition` or via *Actions → Build Cutefish
Edition → Run workflow* (choose `x86_64`, `arm64` or `both`; default `x86_64`).
No GPG secrets are needed — the output is unsigned.

Push **both** repositories to forks under the same GitHub owner, because
`.github/actions/submodule-cutefish` rewrites the submodule URL to
`https://github.com/<owner>/helium.git`:

```sh
cd helium-chromium
git remote add fork git@github.com:<owner>/helium.git
git push fork cutefish-edition

cd ..
git remote add fork git@github.com:<owner>/helium-linux.git
git push fork cutefish-edition           # also updates the submodule pointer
```

Into `build/release/`:
`helium-cutefish-<ver>-x86_64_linux.tar.xz`,
`helium-cutefish-<ver>-x86_64.AppImage`,
`helium-cutefish-<ver>-x86_64_symbols.zip`, and the `.deb` / `.rpm`.
`appimagetool` and `debbuild` are optional — the script reports which one it
skipped. See `package/cutefish/README.md` for the identity table.

## The patch bundles in `export/`

Two bundles let someone rebuild this edition from clean upstream checkouts without
cloning these branches: `export/overlay/` (the Chromium toolkit commits, against
Helium `e90dedf8`) and `export/platform/` (the packaging, CI and documentation
commits, against helium-linux `d55d89c9`).

```sh
# overlay, run in helium-chromium
git format-patch e90dedf85ec38c4fdf6baf7374faedf627c8c736..HEAD -o export/overlay

# platform, run here
git format-patch d55d89c9b21acbdddcf142ea32abcda4f83201dd..HEAD -o export/platform \
    -- . ':(exclude)export'
```

The exclusion is not cosmetic. Every commit that touches `export/` would otherwise
carry the entire bundle inside its diff, so each refresh would embed the previous
refresh — the set grew to 30 MB, with one patch that was 89,649 lines of other
patches. With `export/` filtered out it is 8.0 MB (7.7 MB of platform patches, 0.29 MB of overlay) and it stops compounding. The
trade is exact and stated: the replay reproduces the branch everywhere except
`export/`, which is the bundle itself, and a commit whose whole change was inside
`export/` drops out of the bundle (`format-patch` skips empty filtered diffs, which
is what happened to `40cc5b6`).

Refresh both after moving either tip, then check them the way the CI check is
checked — fresh clone, checkout the base, `git am -3` with an explicit committer
identity, then `diff -r` against the working tree with `.git`, `build/`,
`helium-chromium` and `export/` excluded. `docs/logs/reapply-export-bundles.log` is
the last time that was run, with the raw `git am` output.

## Release

`.github/workflows/publish-cutefish.yml` turns a finished build into a release. It
needs no secrets — only the workflow token, which it asks of the repository as
`permissions: {actions: read, contents: write}` — and runs on its own when
`Build Cutefish Edition` succeeds on `cutefish-edition`; it can also be run by hand
with a `run_id` (and a `dry_run` that stops before creating anything). **On this
repository the token it is handed is read-only**, because
`Settings → Actions → General → Workflow permissions` is set to "Read repository
permissions" and a `permissions:` key cannot raise a token above that default; both
real CI attempts failed with `HTTP 403: Resource not accessible by integration` on
`POST /releases` (runs 51593463548 and 51593895216, and `docs/LIMITATIONS.md` 24).
Until the switch is moved, run the script by hand with a personal token — that is how
`0.23.4.1-cutefish-b2` was published, and `docs/logs/publish-cutefish-b2.log` is that
run's record. All the logic is `.github/scripts/publish-cutefish.sh`:

1. read the run, refuse it unless it belongs to `.github/workflows/build-cutefish.yml`
   and ended `completed` / `success`;
2. take only the `helium-cutefish-*` artifacts — not `build-cache-*` (~5 GB) or
   `docker-image-*` (~660 MB) — and read `<ver>` out of their names;
3. download them, `sha256sum` each file, write
   `helium-cutefish-<ver>-checksums.sha256` (the packager produces no checksums;
   these are computed from the bytes that arrived);
4. pick a tag that does not exist yet: `<ver>-cutefish`, else `<ver>-cutefish-b2`,
   `-b3`, … — nothing is ever deleted, overwritten or retagged;
5. create the release on the build's commit, marked **latest**, with a table of
   files, sizes, hashes, the build run link, the platform and overlay SHAs, the
   install commands, a **Changes since `<previous tag>`** list for both
   repositories, and the screenshots that exist at the commit that was built.

The previous release is chosen by ancestry, not by date: every published,
non-prerelease tag is compared against this build and the newest one that is an
ancestor wins — release `created_at` lies (a hand-made release can be created
after the one it precedes), and diffing against an off-history commit would list
commits this build does not contain. The change lists come from the compare API,
so the job needs no git checkout; merge commits are dropped and a list over 40
commits is truncated with a count of the remainder. Screenshots are linked from
`raw.githubusercontent.com` at that same commit — the publisher does not re-render
anything, and says so in the notes.

`docs/images/social-preview.png` is not part of that. It is a composite of three
committed captures, made by `tools/cutefish/make_social_preview.sh`;
`docs/RENDERING.md` §3 covers what it is and why setting it as the repository's
own preview card has to be done in the web UI.

Why the `-b2` suffix: `helium_version.py` builds the version from
`helium-chromium/version.txt`, `chromium_version.txt`, `revision.txt` and this
repo's `revision.txt` (0.23.4.1 = 0 / 159−136 / 4 / 1), so a rebuild that only
changes the overlay keeps the same version string. Bumping `revision.txt` in this
repo is what moves it (0.23.4.1 → 0.23.4.2).

`deb-repo.yml` is upstream's and is **not usable here**: it signs an apt
repository and this fork has no `GPG_PRIVATE_KEY` / `GPG_PASSPHRASE` secrets
(`pubkey.asc` in the tree is upstream's key). Its first step now detects that and
the job ends with a notice instead of failing every release; set the two secrets
and put the matching public key in `pubkey.asc` and the rest of the job runs
unchanged.

## Install

```sh
# Debian/Ubuntu
sudo dpkg -i build/release/helium-cutefish-bin_*_amd64.deb
# Fedora/openSUSE
sudo rpm -i build/release/helium-cutefish-bin-<ver>-1.x86_64.rpm

# any distro, from the tarball
sudo ./package/cutefish/install-cutefish.sh install \
    build/release/helium-cutefish-<ver>-x86_64_linux.tar.xz

# no root at all
PREFIX="$HOME/.local" ./package/cutefish/install-cutefish.sh install <tarball>
export PATH="$HOME/.local/bin:$PATH"

# AppImage
chmod +x build/release/helium-cutefish-<ver>-x86_64.AppImage
./build/release/helium-cutefish-<ver>-x86_64.AppImage
```

What lands where:

| path | from |
| --- | --- |
| `/opt/helium-cutefish/` | the runtime files listed in `package/runtime-files.txt` |
| `/usr/bin/helium-cutefish` | symlink to `helium-cutefish-wrapper` |
| `/usr/share/applications/com.cutefish.helium.desktop` | `package/cutefish/` |
| `/usr/share/metainfo/com.cutefish.helium.metainfo.xml` | `package/cutefish/` |
| `/usr/share/icons/hicolor/{16,22,24,32,48,64,96,128,256,512}x…/apps/helium-cutefish.png`, `scalable/apps/helium-cutefish.svg` | `package/cutefish/icons/` |
| `/etc/apparmor.d/helium-cutefish-bin` | `apparmor.cfg`, only when AppArmor is present |

Start it from the menu as **Helium** — that is the display name in
`com.cutefish.helium.desktop`, in the metainfo `<name>` and in the AppImage
metadata, so the launcher and the dock both read the plain name — or:

```sh
helium-cutefish
```

To see the Cutefish styling on a non-Cutefish session:

```sh
XDG_CURRENT_DESKTOP=Cutefish helium-cutefish
```

Without a running `org.cutefish.Services` the browser falls back to the toolkit
defaults and logs `org.cutefish.Services is not running; keeping the toolkit
defaults` at `VLOG(1)`.

## Remove

```sh
sudo dpkg -r helium-cutefish-bin      # .deb
sudo rpm -e helium-cutefish-bin       # .rpm
sudo ./package/cutefish/install-cutefish.sh uninstall
```

The packages' `%postun` / prerm removes the AppArmor profile and refreshes the
desktop and icon caches. Nothing deletes your profile: bookmarks, passwords and
extensions live in `~/.config/helium-cutefish` on a Cutefish session (see
`package/cutefish/README.md`); cache is in the matching `.cache` directory.

## If you cannot build here

This sandbox has 4 cores, 7.5 GiB RAM, no swap and 16 GiB free disk, which is
below what a Chromium build needs, so **no binary was produced here**. The source
tree, the thirteen patches, the packaging and the CI workflow are complete and
validated; the build
itself has to run on a machine that meets the requirements above. The exact
commands are the ones in this file — nothing about them is speculative.
