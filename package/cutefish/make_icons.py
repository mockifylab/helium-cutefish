#!/usr/bin/env python3
# Copyright 2026 The Helium Authors
# You can use, redistribute, and/or modify this source code under
# the terms of the GPL-3.0 license that can be found in the LICENSE file.
"""Render the Cutefish Edition PNG icon set from the vector SVG.

The source of truth is the hand-written, pure-vector scalable icon at
icons/hicolor/scalable/apps/helium-cutefish.svg (64-unit Cutefish plate with
continuous corners, per cutefish-application-plate.svg).  This script rasterises
it at every size upstream ships for Helium into
icons/hicolor/<size>x<size>/apps/helium-cutefish.png.

Rasteriser order: rsvg-convert (librsvg), inkscape, cairosvg, then ImageMagick
`convert`.  Any of them gives clean antialiased edges; rsvg-convert is used by
the packaging CI image when installed via librsvg2-bin.

source/helium-cutefish-master.png is the original AI-generated raster sketch;
it is kept for reference only and is no longer read by this script.
"""

import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ICONS = os.path.join(HERE, "icons")
SVG = os.path.join(ICONS, "hicolor", "scalable", "apps", "helium-cutefish.svg")
SIZES = (16, 22, 24, 32, 48, 64, 96, 128, 256, 512)


def render(size, out_path):
    if shutil.which("rsvg-convert"):
        subprocess.run(
            ["rsvg-convert", "--width", str(size), "--height", str(size),
             "--output", out_path, SVG],
            check=True)
        return "rsvg-convert"
    if shutil.which("inkscape"):
        subprocess.run(
            ["inkscape", SVG, "--export-type=png",
             "--export-filename=" + out_path,
             "--export-width=%d" % size, "--export-height=%d" % size],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return "inkscape"
    try:
        import cairosvg  # type: ignore
    except ImportError:
        cairosvg = None
    if cairosvg is not None:
        cairosvg.svg2png(url=SVG, write_to=out_path,
                         output_width=size, output_height=size)
        return "cairosvg"
    if shutil.which("convert"):
        subprocess.run(
            ["convert", "-background", "none", "-density", str(72 * size // 16),
             SVG, "-resize", "%dx%d" % (size, size), out_path],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return "convert"
    raise SystemExit("no SVG rasteriser found (install librsvg2-bin)")


def main():
    if not os.path.exists(SVG):
        raise SystemExit("missing vector source: %s" % SVG)
    with tempfile.TemporaryDirectory() as tmp:
        probe = os.path.join(tmp, "probe.png")
        tool = render(64, probe)
        print("rasteriser: %s" % tool)
    for size in SIZES:
        icon_dir = os.path.join(ICONS, "hicolor", "%dx%d" % (size, size), "apps")
        os.makedirs(icon_dir, exist_ok=True)
        out = os.path.join(icon_dir, "helium-cutefish.png")
        render(size, out)
        if os.path.exists(out):
            os.chmod(out, 0o644)
    total = 0
    for root, dirs, files in os.walk(ICONS):
        for name in sorted(files):
            path = os.path.join(root, name)
            total += os.path.getsize(path)
            print("%7d  %s" % (os.path.getsize(path), os.path.relpath(path, HERE)))
    print("total: %d bytes" % total)
    return 0


if __name__ == "__main__":
    sys.exit(main())
