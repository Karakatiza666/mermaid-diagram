#!/usr/bin/env python3
"""Check SVGs in Chromium: each text is inside its picture, and no text covers another one.

The browser measures the texts, so this checks the text measure of the package too.

Usage: python3 -I tests/overlap.py CHROME INTER_FONT SVG...
CHROME is a headless Chromium. INTER_FONT is a .ttf of Inter Regular.
"""
import html
import json
import pathlib
import re
import subprocess
import sys
import tempfile

chrome, font, files = sys.argv[1], pathlib.Path(sys.argv[2]).resolve(), sys.argv[3:]

SCRIPT = """
document.fonts.load('16px Inter').then(() => {
  const wrong = [];
  let texts = 0;
  // The corners of a text on the screen, 1px in from its box.
  const corners = (t) => {
    const b = t.getBBox(), m = t.getScreenCTM(), i = Math.min(1, b.width / 4);
    return [[b.x + i, b.y + 1], [b.x + b.width - i, b.y + 1], [b.x + b.width - i, b.y + b.height - 1], [b.x + i, b.y + b.height - 1]]
      .map(([x, y]) => [m.a * x + m.c * y + m.e, m.b * x + m.d * y + m.f]);
  };
  // Two rectangles are apart when they are apart along a side of one of them.
  const apart = (p, q) => [p, q].some((r) => [[r[0], r[1]], [r[1], r[2]]].some(([a, b]) => {
    const [x, y] = [b[0] - a[0], b[1] - a[1]];
    const on = (r) => r.map((c) => c[0] * x + c[1] * y);
    const [u, v] = [on(p), on(q)];
    return Math.max(...u) <= Math.min(...v) || Math.max(...v) <= Math.min(...u);
  }));
  for (const svg of document.querySelectorAll('svg')) {
    const box = svg.getBoundingClientRect();
    const all = [...svg.querySelectorAll('text')].filter((t) => t.textContent).map((t) => {
      const c = corners(t), x = c.map((p) => p[0]), y = c.map((p) => p[1]);
      return { t, c, l: Math.min(...x), r: Math.max(...x), u: Math.min(...y), d: Math.max(...y) };
    });
    texts += all.length;
    all.forEach((a, n) => {
      if (a.l < box.left || a.u < box.top || a.r > box.right || a.d > box.bottom)
        wrong.push(svg.dataset.file + ': outside: ' + a.t.textContent);
      for (const b of all.slice(n + 1))
        if (a.l < b.r && b.l < a.r && a.u < b.d && b.u < a.d && !apart(a.c, b.c))
          wrong.push(svg.dataset.file + ': covers: ' + a.t.textContent + ' | ' + b.t.textContent);
    });
  }
  const out = document.createElement('pre');
  out.id = 'result';
  out.textContent = JSON.stringify({ texts, wrong });
  document.body.replaceChildren(out);
});
"""

texts, wrong = 0, []
for start in range(0, len(files), 100):
    svgs = "".join(
        pathlib.Path(f).read_text().replace("<svg ", f'<svg data-file="{html.escape(pathlib.Path(f).name)}" ', 1).replace("max-width: 100%; height: auto", "display: block")
        for f in files[start:start + 100]
    )
    with tempfile.TemporaryDirectory() as folder:
        page = pathlib.Path(folder, "page.html")
        page.write_text(f"<!doctype html><meta charset=utf-8><style>@font-face{{font-family:Inter;src:url('{font.as_uri()}')}}</style><body>{svgs}<script>{SCRIPT}</script>")
        shown = subprocess.run(
            [chrome, "--headless", "--no-sandbox", "--disable-gpu", "--allow-file-access-from-files", f"--user-data-dir={folder}/profile", "--virtual-time-budget=60000", "--dump-dom", page.as_uri()],
            capture_output=True, text=True, timeout=300,
        ).stdout
    found = re.search(r'<pre id="result">(.*?)</pre>', shown, re.S)
    if not found:
        sys.exit("overlap.py: the page gave no result")
    result = json.loads(html.unescape(found[1]))
    texts += result["texts"]
    wrong += result["wrong"]
print(f"{len(files)} pictures with {texts} texts, {len(wrong)} wrong")
print("\n".join(wrong[:40]))
sys.exit(1 if wrong or texts == 0 else 0)
