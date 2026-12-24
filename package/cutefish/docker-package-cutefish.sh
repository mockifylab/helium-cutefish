#!/usr/bin/env bash
# Copyright 2026 The Helium Authors
# You can use, redistribute, and/or modify this source code under
# the terms of the GPL-3.0 license that can be found in the LICENSE file.
#
# Like package/docker-package.sh but runs the Cutefish Edition packager
# (package/cutefish/package-cutefish.sh) inside the same packager image, so the
# .deb (debbuild), AppImage (appimagetool) and tarball are built with the exact
# tool versions upstream packages with.
#
set -euo pipefail

_current_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"
_root_dir="$(cd "${_current_dir}/../.." && pwd)"
_git_submodule="helium-chromium"

_image="helium-chromium-trixie-slim:packager"
_user_uidgid="$(id -u):$(id -g)"
_docker_image_args=()
_make_deb=${MAKE_DEB:-0}

if [ "$_user_uidgid" != "0:0" ]; then
    _docker_image_args+=(--build-arg "UID=$(id -u)")
    _docker_image_args+=(--build-arg "GID=$(id -g)")
fi

docker buildx build --load -t "${_image}" -f "${_root_dir}/docker/package.Dockerfile" "${_docker_image_args[@]}" .

[ -n "$(ls -A "${_root_dir}/${_git_submodule}" 2>/dev/null || true)" ] || git -C "${_root_dir}" submodule update --init --recursive

cd "${_root_dir}" && docker run --rm -i \
    -u "${_user_uidgid}" \
    -e APPIMAGE_EXTRACT_AND_RUN=1 \
    -e HOME=/home/builder \
    -e "MAKE_DEB=$_make_deb" \
    -v "${_root_dir}:/repo" \
    "${_image}" bash "/repo/package/cutefish/package-cutefish.sh" "$@"
