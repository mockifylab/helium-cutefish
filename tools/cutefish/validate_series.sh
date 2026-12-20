#!/usr/bin/env bash
# Copyright 2026 The Helium Authors
# You can use, redistribute, and/or modify this source code under
# the terms of the GPL-3.0 license that can be found in the LICENSE file.
#
# Validates the whole patch series the way CI does: unapply, validate against
# pristine files, reapply.  Run from anywhere; set CUTEFISH_SRC if build/src is
# not the Chromium tree.
set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
main_repo="$root/helium-chromium"
src="${CUTEFISH_SRC:-$root/build/src}"

export QUILT_PATCHES="$main_repo/patches"
export QUILT_SERIES="$QUILT_PATCHES/series"
export QUILT_REFRESH_ARGS="-p ab --no-timestamps --no-index --strip-trailing-whitespace"
export QUILT_DIFF_ARGS="-p ab --no-timestamps --no-index"
export LC_ALL=C

echo "tree: $src"
cd "$src" || exit 2

echo "=== pop -a ==="
quilt --quiltrc - pop -a 2>&1 | tail -n 3
echo "POP_EXIT=$?"

cd "$main_repo" || exit 2
echo "=== validate_patches ==="
python3 devutils/validate_patches.py -l "$src" -v 2>&1 | tail -n 20
echo "VALIDATE_EXIT=${PIPESTATUS[0]}"

cd "$src" || exit 2
echo "=== push -a ==="
quilt --quiltrc - push -a 2>&1 | tail -n 3
echo "PUSH_EXIT=$?"
