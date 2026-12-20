#!/bin/sh
# Copyright 2026 The Helium Authors
# You can use, redistribute, and/or modify this source code under
# the terms of the GPL-3.0 license that can be found in the LICENSE file.

# Launcher for the Cutefish Edition.  Same shape as package/helium-wrapper.sh:
# the real binary sits next to this script inside /opt/helium-cutefish.

# Replaced when packaging, so bug reports say where the build came from.
export CHROME_VERSION_EXTRA="cutefish"

CHROME_WRAPPER="$(readlink -f "$0")"
HERE="$(dirname "$CHROME_WRAPPER")"
export CHROME_WRAPPER
export LD_LIBRARY_PATH="$HERE:$HERE/lib:$HERE/lib.target${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}"

# The profile is shared with Helium on purpose: ~/.config/net.imput.helium, as
# set by data_dir_basename in chrome/common/chrome_paths_linux.cc.  Set
# HELIUM_CONFIG_HOME (read by the same function) to keep the two editions apart.

exec "$HERE/helium" "$@"
