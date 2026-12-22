#!/bin/bash
set -euxo pipefail

_base_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && cd ../.. && pwd)"
_cache_tar="${_base_dir}/.github/cache/build-cache-$ARCH.tar.zst"

cd "$_base_dir"

[ -d "build" ] || exit 1

mkdir -p "$(dirname "$_cache_tar")"
rm -rf "build/download_cache"

# --format=pax is not cosmetic: the default gnu header stores mtimes in whole
# seconds, while siso's file keys (.siso_fs_state) keep nanoseconds.  A tree
# restored from a gnu-format tar therefore has every output with an mtime that
# no longer matches its own state, so siso rebuilds all of them and the cache
# buys nothing.  Run 50731255017 showed this: build_part_01 through
# build_part_05 all started with "build start: Ready 8882 Pending 87883" and
# 26210 of the 26212 targets compiled in build_part_05 had already been
# compiled in build_part_04.  With pax headers the mtimes survive the round
# trip and a restored tree builds with 0 steps.
tar --format=pax -cf - "build" | zstd -f -T0 -3 -o "${_cache_tar}"
