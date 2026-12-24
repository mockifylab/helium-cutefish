#!/usr/bin/env bash
# Copyright 2026 The Helium Authors
# You can use, redistribute, and/or modify this source code under
# the terms of the GPL-3.0 license that can be found in the LICENSE file.
#
# Publishes the packages produced by one "Build Cutefish Edition" run as a
# GitHub release.  Called by .github/workflows/publish-cutefish.yml, but it is a
# plain script: run it by hand with GH_TOKEN set and it does the same thing.
#
# Environment:
#   PUBLISH_RUN_ID    run id to publish                        (required)
#   PUBLISH_DRY_RUN   "true" to resolve, download and verify
#                     without creating anything                (default false)
#   PUBLISH_DIR       where to unpack the packages             (default ./dist)
#   GITHUB_REPOSITORY owner/name of the platform repo          (set by Actions)
#   GH_TOKEN          token used by gh; the workflow's default GITHUB_TOKEN is
#                     enough (it needs actions:read and contents:write)
#
# Rules it follows, deliberately:
#   - it only publishes runs of .github/workflows/build-cutefish.yml that ended
#     "success", so a failed or cancelled chain can never put up a release;
#   - it never deletes, overwrites or moves anything that already exists.  Each
#     build gets its own tag: <version>-cutefish for the first one, then
#     <version>-cutefish-b2, -b3, ... because this fork's version number comes
#     from Chromium's release and revision, and does not move when only the
#     overlay changes;
#   - the release it creates is marked latest, so /releases/latest and the
#     "Latest" badge point at the newest build;
#   - every file is hashed after download and the hashes go both into the notes
#     and into a checksums file, so the release page says which build it serves.

set -euo pipefail

run_id="${PUBLISH_RUN_ID:-}"
dry_run="${PUBLISH_DRY_RUN:-false}"
out_dir="${PUBLISH_DIR:-dist}"
repo="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY must be owner/name}"
build_workflow=".github/workflows/build-cutefish.yml"

if [ -z "$run_id" ]; then
    echo "::error::PUBLISH_RUN_ID is not set"
    exit 2
fi
command -v gh >/dev/null 2>&1 || { echo "::error::gh is not on PATH"; exit 2; }
command -v jq >/dev/null 2>&1 || { echo "::error::jq is not on PATH"; exit 2; }

# compare_commits <owner/repo> <base sha> <head sha>: prints "<count>\t- `sha7` subject…"
# via the compare API, so no git history has to be fetched in this job.
compare_commits() {
    local slug="$1" base="$2" head="$3" json n body
    if [ -z "$base" ] || [ -z "$head" ] || [ "$base" = "unknown" ] || [ "$head" = "unknown" ]; then
        printf '0\t\n'
        return 0
    fi
    # A failed compare must be visible: silently printing "0 commits" would make
    # the release notes claim nothing changed when the API just did not answer.
    if ! json="$(gh api "repos/$slug/compare/$base...$head" 2>/dev/null)"; then
        echo "::warning::could not compare $slug $base...$head; that repository's changelog is omitted" >&2
        printf '0\t\n'
        return 0
    fi
    n="$(jq '.commits | length' <<<"$json")"
    body="$(jq -r '[.commits[] | select((.commit.message | split("\n")[0] | startswith("Merge ")) | not)]
                   | .[0:40][]
                   | "- `\(.sha[0:7])` \(.commit.message | split("\n")[0])"' <<<"$json")"
    if [ "${n:-0}" -gt 40 ]; then
        body="$body
- …and $((n - 40)) more"
    fi
    printf '%s\t%s\n' "${n:-0}" "$body"
}

say() { echo "$*"; }
group() { echo "::group::$*"; }
endgroup() { echo "::endgroup::"; }

# a tag is taken if either a release or a git tag of that name exists
tag_taken() {
    gh api "repos/$repo/releases/tags/$1" >/dev/null 2>&1 && return 0
    gh api "repos/$repo/git/ref/tags/$1" >/dev/null 2>&1
}

# --------------------------------------------------------------------------
# 1. the build run, and what it actually was
# --------------------------------------------------------------------------
group "Resolving run $run_id of $repo"
run_json="$(gh api "repos/$repo/actions/runs/$run_id")"
workflow_path="$(jq -r ".path // .workflow_path // \"<unknown>\"" <<<"$run_json")"
run_name="$(jq -r .name <<<"$run_json")"
status="$(jq -r .status <<<"$run_json")"
conclusion="$(jq -r '.conclusion // "none"' <<<"$run_json")"
head_sha="$(jq -r .head_sha <<<"$run_json")"
head_branch="$(jq -r .head_branch <<<"$run_json")"
run_number="$(jq -r .run_number <<<"$run_json")"
run_url="$(jq -r .html_url <<<"$run_json")"
attempt="$(jq -r .run_attempt <<<"$run_json")"
endgroup

say "run          $run_number ($run_id) $run_name"
say "workflow     $workflow_path"
say "branch       $head_branch @ $head_sha"
say "status       $status / $conclusion"

if [ "$workflow_path" != "$build_workflow" ]; then
    echo "::error::run $run_id belongs to '$workflow_path', not $build_workflow"
    exit 1
fi
if [ "$status" != "completed" ] || [ "$conclusion" != "success" ]; then
    echo "::error::run $run_id is $status/$conclusion; only successful builds are published"
    exit 1
fi
[ "$attempt" = "1" ] || say "note: publishing attempt $attempt of run $run_number"

# --------------------------------------------------------------------------
# 2. the package artifacts of that run, and only those
#    (the chain also uploads build-cache-* at ~5 GB and docker-image-* at ~660 MB)
# --------------------------------------------------------------------------
group "Artifacts"
mapfile -t artifacts < <(
    gh api "repos/$repo/actions/runs/$run_id/artifacts?per_page=100" \
        --jq '.artifacts[] | select(.expired == false)
              | .name | select(startswith("helium-cutefish-"))'
)
endgroup

if [ "${#artifacts[@]}" -eq 0 ]; then
    echo "::error::run $run_id produced no helium-cutefish-* artifact"
    exit 1
fi
for a in "${artifacts[@]}"; do say "artifact     $a"; done

# every artifact name is helium-cutefish-<version>-<arch>-<kind>
version=""
for a in "${artifacts[@]}"; do
    if [[ "$a" =~ ^helium-cutefish-([^-]+)-(.+)-(deb|AppImage|linux)$ ]]; then
        v="${BASH_REMATCH[1]}"
        if [ -n "$version" ] && [ "$version" != "$v" ]; then
            echo "::error::artifact names disagree about the version ($version vs $v)"
            exit 1
        fi
        version="$v"
    else
        echo "::warning::unrecognised artifact name, skipped: $a"
    fi
done
if [ -z "$version" ]; then
    echo "::error::could not read a version out of the artifact names"
    exit 1
fi
say "version      $version"

# --------------------------------------------------------------------------
# 3. download, then hash what arrived
# --------------------------------------------------------------------------
rm -rf "$out_dir"
mkdir -p "$out_dir"
group "Downloading into $out_dir"
for a in "${artifacts[@]}"; do
    gh run download "$run_id" --repo "$repo" --name "$a" --dir "$out_dir"
done
endgroup

# each upload step above carried exactly one path, so every artifact holds one
# file; flatten anyway in case that ever changes
find "$out_dir" -mindepth 2 -type f -exec mv {} "$out_dir"/ \;
find "$out_dir" -mindepth 1 -maxdepth 1 -type d -empty -delete

mapfile -t files < <(
    find "$out_dir" -maxdepth 1 -type f \
        \( -name '*.AppImage' -o -name '*.deb' -o -name '*.tar.xz' \) -printf '%f\n' | sort
)
if [ "${#files[@]}" -eq 0 ]; then
    echo "::error::no .AppImage, .deb or .tar.xz among the downloaded files"
    exit 1
fi

checksums_name="helium-cutefish-$version-checksums.sha256"
checksums="$out_dir/$checksums_name"
group "Hashes"
: >"$checksums"
for f in "${files[@]}"; do
    size="$(stat -c %s "$out_dir/$f")"
    if [ "$size" -eq 0 ]; then
        echo "::error::$f arrived as an empty file"
        exit 1
    fi
    hash="$(sha256sum "$out_dir/$f" | cut -d' ' -f1)"
    printf '%s  %s\n' "$hash" "$f" >>"$checksums"
    say "$f  $size bytes  $hash"
done
endgroup
for pat in '*.deb' '*.AppImage' '*.tar.xz'; do
    if [ "$(find "$out_dir" -maxdepth 1 -name "$pat" | wc -l)" -eq 0 ]; then
        echo "::warning::this build carries no $pat package"
    fi
done

# --------------------------------------------------------------------------
# 4. a tag for this build; existing releases are left alone
# --------------------------------------------------------------------------
group "Choosing a tag"
tag="$version-cutefish"
if tag_taken "$tag"; then
    n=2
    while tag_taken "$version-cutefish-b$n"; do
        n=$((n + 1))
    done
    tag="$version-cutefish-b$n"
fi
say "tag          $tag"
endgroup

# --------------------------------------------------------------------------
# 5. notes, written from what was just measured
# --------------------------------------------------------------------------
sub_sha="$(gh api "repos/$repo/contents/helium-chromium?ref=$head_sha" --jq .sha 2>/dev/null || echo unknown)"
owner="${repo%/*}"

# the previous published release, if any, and the commits between it and this build
group "Changes since the previous release"
# The previous release is the newest published one whose commit is an ancestor of
# this build — release created_at is not it (a hand-made release can be created
# before the one it precedes), and a release of a commit that is not on this
# history would produce a meaningless diff.
prev_tag=""; prev_sha=""; prev_sub=""; prev_ahead=-1
releases_json="$(gh api "repos/$repo/releases?per_page=100" 2>/dev/null || echo '[]')"
while IFS= read -r candidate; do
    [ -n "$candidate" ] || continue
    cand_sha="$(gh api "repos/$repo/commits/refs/tags/$candidate" --jq .sha 2>/dev/null || true)"
    [ -n "$cand_sha" ] || continue
    cmp="$(gh api "repos/$repo/compare/$cand_sha...$head_sha" 2>/dev/null || true)"
    [ -n "$cmp" ] || continue
    state="$(jq -r .status <<<"$cmp")"
    ahead="$(jq -r .ahead_by <<<"$cmp")"
    say "candidate    $candidate @ ${cand_sha:0:7} vs this build: $state (+$ahead)"
    if [ "$state" = ahead ] && [ "$ahead" -gt "$prev_ahead" ]; then
        prev_ahead="$ahead"; prev_tag="$candidate"; prev_sha="$cand_sha"
    fi
done < <(jq -r --arg tag "$tag" '.[] | select(.draft == false and .prerelease == false
        and .tag_name != $tag) | .tag_name' <<<"$releases_json")

if [ -n "$prev_sha" ]; then
    prev_sub="$(gh api "repos/$repo/contents/helium-chromium?ref=$prev_sha" --jq .sha 2>/dev/null || echo "")"
fi
say "previous     ${prev_tag:-none}  ${prev_sha:0:7}  overlay ${prev_sub:0:7}"

changes_platform="$(compare_commits "$repo" "$prev_sha" "$head_sha")"
changes_overlay="$(compare_commits "$owner/helium" "$prev_sub" "$sub_sha")"
say "commits      platform ${changes_platform%%$'\t'*}, overlay ${changes_overlay%%$'\t'*}"
endgroup

# screenshots that exist in the tree at the commit that was built
group "Screenshots in the tree"
shots="$(gh api "repos/$repo/contents/docs/screenshots?ref=$head_sha" \
    --jq '.[] | select(.name | endswith(".png")) | .name' 2>/dev/null)" || {
    echo "::warning::could not list docs/screenshots at $head_sha; the notes get no images" >&2
    shots=""
}
say "$(tr '\n' ' ' <<<"$shots")"
endgroup

notes="$out_dir/notes.md"
{
    echo "Helium Cutefish Edition \`$version\`, built by GitHub Actions from"
    echo "\`$head_branch\` at \`$head_sha\`, with \`helium-chromium\` at \`$sub_sha\`."
    echo
    echo "- build run: [$run_number]($run_url) (\`$run_id\`)"
    echo "- platform source: https://github.com/$repo/tree/$head_sha"
    echo "- Chromium overlay: https://github.com/$owner/helium/tree/$sub_sha"
    echo
    if [ -n "${prev_tag:-}" ]; then
        echo "## Changes since \`$prev_tag\`"
        echo
        if [ -n "${changes_overlay%%$'\t'*}" ] && [ "${changes_overlay%%$'\t'*}" != "0" ]; then
            echo "**helium-chromium** (the Chromium overlay — patches and \`//ui/cutefish\`):"
            echo
            printf '%s\n' "${changes_overlay#*$'\t'}"
            echo
        fi
        if [ -n "${changes_platform%%$'\t'*}" ] && [ "${changes_platform%%$'\t'*}" != "0" ]; then
            echo "**helium-cutefish** (packaging, CI, docs):"
            echo
            printf '%s\n' "${changes_platform#*$'\t'}"
            echo
        fi
    else
        echo "## Changes"
        echo
        echo "No earlier release to compare with; see the build run above."
        echo
    fi
    if [ -n "$shots" ]; then
        echo "## Screenshots"
        echo
        echo "The captures committed in this source tree. They are *not* re-shot by"
        echo "this workflow — \`docs/RENDERING.md\` says which binaries each one came"
        echo "from, and it is updated when a build is photographed."
        echo
        while IFS= read -r s; do
            [ -n "$s" ] || continue
            echo "![$s](https://raw.githubusercontent.com/$repo/$head_sha/docs/screenshots/$s)"
        done <<<"$shots"
        echo
    fi
    echo "## Files"
    echo
    echo "| file | bytes | sha256 |"
    echo "| --- | --- | --- |"
    while IFS= read -r line; do
        hash="${line%% *}"
        f="${line#*  }"
        echo "| \`$f\` | $(stat -c %s "$out_dir/$f") | \`$hash\` |"
    done <"$checksums"
    echo
    echo "The hashes are computed in this publishing job from the bytes the build"
    echo "run uploaded. \`$checksums_name\` repeats them."
    echo
    echo "## Install"
    echo
    echo '```sh'
    echo "# AppImage"
    echo "chmod +x helium-cutefish-$version-x86_64.AppImage"
    echo "./helium-cutefish-$version-x86_64.AppImage"
    echo
    echo "# .deb"
    echo "sudo apt install ./helium-cutefish-bin_${version}-1_amd64.deb"
    echo
    echo "# tarball, with the desktop integration (the installer lives in the repo;"
    echo "#  PREFIX=/usr/local by default, PREFIX=\"\$HOME/.local\" for a user install)"
    echo "curl -LO https://github.com/$repo/raw/$head_branch/package/cutefish/install-cutefish.sh"
    echo "bash install-cutefish.sh install helium-cutefish-$version-x86_64_linux.tar.xz"
    echo '```'
    echo
    echo "## What this is"
    echo
    echo "Helium for Linux rebuilt on the Cutefish OS design system: patched"
    echo "Chromium Views, not a theme and not an extension. Each patch and what it"
    echo "changes is listed in \`docs/CUTEFISH-UI.md\`; what is still missing or"
    echo "unproven is in \`docs/LIMITATIONS.md\`; how the files above were produced"
    echo "is in \`docs/BUILDING.md\`. Privacy, networking, extensions and the"
    echo "updater are upstream's, untouched."
} >"$notes"

group "Notes"
cat "$notes"
endgroup

# --------------------------------------------------------------------------
# 6. publish
# --------------------------------------------------------------------------
payload=()
for f in "${files[@]}"; do payload+=("$out_dir/$f"); done
payload+=("$checksums")

# --------------------------------------------------------------------------
# 6. the same two guards upstream's release action uses: the commit must be on
#    the default branch, and the assets that end up published must be the bytes
#    that were downloaded.  (Upstream uses imputnet/immutable-release@v1, which
#    additionally requires "release immutability" to be switched on for the
#    repository; this fork has it off, so the check below reports it instead of
#    failing on it.)
# --------------------------------------------------------------------------
group "Checking the target"
default_branch="$(gh api "repos/$repo" --jq .default_branch)"
compare="$(gh api "repos/$repo/compare/$default_branch...$head_sha" --jq .status)"
say "default      $default_branch"
say "target       $head_sha vs $default_branch: $compare"
case "$compare" in
    identical | behind) ;;
    *)
        echo "::error::$head_sha is '$compare' to $default_branch; refusing to release a commit that is not on the default branch"
        exit 1
        ;;
esac
endgroup

if [ "$dry_run" = "true" ]; then
    say "dry run: would create release $tag targeting $head_sha with:"
    for f in "${payload[@]}"; do say "  $(basename "$f")"; done
    exit 0
fi

# a draft left behind by an earlier attempt is not something to build on
group "Clearing stale drafts of $tag"
gh api --paginate "repos/$repo/releases?per_page=100" \
    | jq -r --arg tag "$tag" '.[] | select(.draft and .tag_name == $tag) | .id' \
    | while read -r id; do
        say "deleting draft $id"
        gh api --method DELETE "repos/$repo/releases/$id"
      done
endgroup

group "Publishing $tag"
gh release create "$tag" --repo "$repo" --target "$head_sha" \
    --title "Helium Cutefish Edition $tag" --notes-file "$notes" --draft \
    "${payload[@]}"
# published without --latest first: only a verified release may claim it
gh release edit "$tag" --repo "$repo" --draft=false --latest=false
endgroup

group "Verifying what GitHub now serves"
release="$(gh api "repos/$repo/releases/tags/$tag")"
# The checksums file is uploaded as an asset too, so it has to appear on both
# sides of the comparison.  Getting this wrong made the first real run of this
# script (release 0.23.4.1-cutefish-b2, manual) fail its own verification with a
# single "0a1" line even though all three package digests matched.
expected="$( { sort "$checksums"
               ( cd "$(dirname "$checksums")" && sha256sum "$(basename "$checksums")" )
             } | sort )"
actual="$(jq -r '.assets[]
    | ((.digest // "sha256:<none>") | ltrimstr("sha256:")) + "  " + .name' \
        <<<"$release" | sort)"
if ! diff <(echo "$expected") <(echo "$actual"); then
    echo "::error::the published assets of $tag do not match the files that were uploaded (< uploaded, > published)"
    exit 1
fi
echo "$actual"
if [ "$(jq -r .immutable <<<"$release")" != "true" ]; then
    echo "::warning::release immutability is off for $repo, so these assets could still be replaced; the digests above are what this job verified at publish time"
fi
endgroup

group "Marking latest"
ours="$(jq -r .created_at <<<"$release")"
if latest="$(gh api "repos/$repo/releases/latest" --jq .created_at 2>&1)"; then
    if [[ "$latest" > "$ours" ]]; then
        say "a release of a newer commit ($latest) is already latest; $tag stays as it is"
    else
        gh release edit "$tag" --repo "$repo" --latest
        say "$tag is now latest"
    fi
else
    [[ "$latest" == *"404"* ]] || { echo "$latest"; exit 1; }
    gh release edit "$tag" --repo "$repo" --latest
    say "$tag is now latest (no previous latest release)"
fi
endgroup

gh release view "$tag" --repo "$repo" --json tagName,url,assets,targetCommitish \
    --jq '"published \(.tagName) -> \(.url)  target=\(.targetCommitish)  assets=\([.assets[].name] | join(", "))"'
