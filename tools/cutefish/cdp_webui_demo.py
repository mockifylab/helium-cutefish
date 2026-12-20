#!/usr/bin/env python3
# Copyright 2026 The Helium Authors
# You can use, redistribute, and/or modify this source code under
# the terms of the GPL-3.0 license that can be found in the LICENSE file.
"""Shows what cutefish/ui/webui-tokens.patch does, on a stock runtime.

The patch changes literal border-radius values in five .css files.  A running
browser built from the *unpatched* tree cannot show that, so this pushes the
same declarations through CDP instead: document-level custom properties for the
two var-based ones, and a <style> inside each open shadow root for the literal
ones.  It proves the selectors exist and what the result looks like; it is not a
substitute for building the patch.

Usage: cdp_webui_demo.py <url> <out-prefix>
"""

import asyncio
import base64
import json
import sys
import time
import urllib.parse
import urllib.request

import websockets

HOST = "http://127.0.0.1:9222"

# Mirrors the hunks in patches/cutefish/ui/webui-tokens.patch
DOC_CSS = (
    "html{--cr-card-border-radius:14px;"           # cr_shared_vars.css
    "--cr-toolbar-search-field-border-radius:8px;}"  # cr_toolbar_search_field.css
)
SHADOW_CSS = {
    "cr-button": ":host{border-radius:10px!important;}"
                 ":host(.floating-button){border-radius:10px!important;}",
    "cr-dialog": "dialog{border-radius:14px!important;}",
    "cr-toast": ":host{border-radius:10px!important;}",
}

INJECT = """
(() => {
  const style = document.createElement('style');
  style.id = 'cutefish-demo';
  style.textContent = %r;
  document.head.appendChild(style);
  let roots = 0;
  const per = %r;
  const walk = (root) => {
    for (const tag in per) {
      for (const el of root.querySelectorAll(tag)) {
        const sr = el.shadowRoot;
        if (!sr || sr.getElementById('cutefish-demo')) continue;
        const s = sr.ownerDocument.createElement('style');
        s.id = 'cutefish-demo';
        s.textContent = per[tag];
        sr.appendChild(s);
        roots++;
      }
    }
    for (const el of root.querySelectorAll('*')) {
      if (el.shadowRoot) walk(el.shadowRoot);
    }
  };
  walk(document);
  return roots;
})()
""" % (DOC_CSS, SHADOW_CSS)


class CDP:
    def __init__(self, ws):
        self.ws = ws
        self.n = 0

    async def send(self, method, **params):
        self.n += 1
        mid = self.n
        await self.ws.send(json.dumps({"id": mid, "method": method, "params": params}))
        while True:
            msg = json.loads(await self.ws.recv())
            if msg.get("id") != mid:
                continue
            if "error" in msg:
                raise RuntimeError(f"{method}: {msg['error']}")
            return msg["result"]


async def main(url, prefix):
    target = json.load(urllib.request.urlopen(
        urllib.request.Request(
            HOST + "/json/new?" + urllib.parse.quote(url, safe=""), method="PUT")))
    print("tab:", target["url"])
    async with websockets.connect(target["webSocketDebuggerUrl"], max_size=64 << 20) as raw:
        cdp = CDP(raw)
        await cdp.send("Page.enable")
        await cdp.send("Runtime.enable")
        await cdp.send("Emulation.setDeviceMetricsOverride",
                       width=1280, height=800, deviceScaleFactor=1, mobile=False)
        time.sleep(3.0)
        await shoot(cdp, prefix + "-before.png")
        n = (await cdp.send("Runtime.evaluate", expression=INJECT,
                            returnByValue=True))["result"]["value"]
        print("shadow roots patched:", n)
        time.sleep(0.6)
        await shoot(cdp, prefix + "-after.png")
    return 0


async def shoot(cdp, path):
    data = (await cdp.send("Page.captureScreenshot", format="png"))["data"]
    with open(path, "wb") as handle:
        handle.write(base64.b64decode(data))
    print("wrote", path)


if __name__ == "__main__":
    sys.exit(asyncio.run(main(sys.argv[1], sys.argv[2])))
