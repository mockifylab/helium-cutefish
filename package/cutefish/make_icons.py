#!/usr/bin/env python3
# Copyright 2026 The Helium Authors
# You can use, redistribute, and/or modify this source code under
# the terms of the GPL-3.0 license that can be found in the LICENSE file.
"""Render the Cutefish Edition icon set from a chroma-keyed master.

The master artwork lives at source/helium-cutefish-master.png with a flat
magenta (#ff00ff) background, because the image generator cannot emit alpha.
This script keys that background out, trims the mark to a square with padding
and writes the hicolor tree plus a scalable icon, exactly the set upstream
ships for Helium itself.
"""

import base64
import io
import math
import os
import sys

from PIL import Image, ImageChops, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
MASTER = os.path.join(HERE, "source", "helium-cutefish-master.png")
ICONS = os.path.join(HERE, "icons")
STAGE = os.path.join(HERE, "build")
KEY = (255, 0, 255)
SIZES = (16, 22, 24, 32, 48, 64, 96, 128, 256, 512)


def key_out(path):
    img = Image.open(path).convert("RGB")
    solid = Image.new("RGB", img.size, KEY)
    # distance from the key colour is the alpha; the ramp is deliberately narrow
    # so the antialiased edge stays a crisp silhouette instead of a halo.
    dist = ImageChops.difference(img, solid).convert("L")
    lo, hi = 45, 85
    alpha = dist.point(
        lambda v: 0 if v < lo else (255 if v > hi else int((v - lo) * 255 / (hi - lo))))
    # median kills stray specks in the field, min erodes the one-pixel magenta fringe
    alpha = alpha.filter(ImageFilter.MedianFilter(3)).filter(ImageFilter.MinFilter(3))
    img.putalpha(alpha)
    return img


def square_pad(img, pad=0.06):
    core = img.getchannel("A").point(lambda v: 255 if v >= 200 else 0)
    box = core.getbbox()
    if box is None:
        raise SystemExit("keyed master is empty")
    img = img.crop(box)
    side = max(img.size)
    out = int(math.ceil(side * (1.0 + 2.0 * pad)))
    canvas = Image.new("RGBA", (out, out), (0, 0, 0, 0))
    canvas.paste(img, ((out - img.width) // 2, (out - img.height) // 2), img)
    return canvas


def main():
    if not os.path.exists(MASTER):
        raise SystemExit("missing master: %s" % MASTER)
    os.makedirs(STAGE, exist_ok=True)
    mark = square_pad(key_out(MASTER))
    mark.save(os.path.join(STAGE, "mark.png"))
    print("mark: %dx%d" % mark.size)

    for size in SIZES:
        icon_dir = os.path.join(ICONS, "hicolor", "%dx%d" % (size, size), "apps")
        os.makedirs(icon_dir, exist_ok=True)
        mark.resize((size, size), Image.LANCZOS).save(
            os.path.join(icon_dir, "helium-cutefish.png"), optimize=True)

    scalable = os.path.join(ICONS, "hicolor", "scalable", "apps")
    os.makedirs(scalable, exist_ok=True)
    buffer = io.BytesIO()
    mark.resize((512, 512), Image.LANCZOS).save(buffer, format="PNG")
    with open(os.path.join(scalable, "helium-cutefish.svg"), "w") as handle:
        handle.write(
            '<?xml version="1.0" encoding="UTF-8"?>\n'
            '<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" '
            'viewBox="0 0 512 512"><title>Helium Cutefish Edition</title>'
            '<image width="512" height="512" href="data:image/png;base64,%s"/></svg>\n'
            % base64.b64encode(buffer.getvalue()).decode())
    for root, dirs, files in os.walk(ICONS):
        for name in sorted(files):
            path = os.path.join(root, name)
            print("%7d  %s" % (os.path.getsize(path), os.path.relpath(path, HERE)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
