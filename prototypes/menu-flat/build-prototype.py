#!/usr/bin/env python3
"""Embed the local prototype sources into one directly openable HTML file."""
from pathlib import Path
import json
import re

root = Path(__file__).resolve().parent
template = (root / "template.html").read_text()
tweaks = (root / "tweaks-panel.jsx").read_text()
export = re.search(r"Object\.assign\(window,\s*\{[^}]+\}\);", tweaks, re.S)
if export is None:
    raise RuntimeError("Cannot find the reusable layout control exports")
tweaks = tweaks[:export.end()]
sources = [(root / "macos-window.jsx").read_text(), tweaks, (root / "app.jsx").read_text()]
script = "\n".join(line for source in sources for line in source.splitlines()
                   if line.strip() and not line.lstrip().startswith("//"))
script = script.replace("</script", "<\\/script")
result = template.replace('<link rel="stylesheet" href="styles.css">',
                          "<style>\n" + (root / "styles.css").read_text() + "\n</style>")
start = result.index('  <script type="text/babel" src="macos-window.jsx">')
end = result.index('</script>', result.index('  <script type="text/babel" src="app.jsx">')) + len('</script>')
result = result[:start] + '  <script type="text/babel">\n' + script + '\n  </script>' + result[end:]
brand_path = root.parents[1] / "Resources/Brand/brand-spec.json"
brand = json.loads(brand_path.read_text())
menu_paths = [{"d": " ".join(segment["op"] + " " + " ".join(str(p) for p in segment["points"])
                           for segment in shape["segments"]),
               "width": shape["width"], "opacity": shape["opacity"]} for shape in brand["menuPaths"]]
result = result.replace('<script type="text/babel">', '<script>window.BRAND_MENU_PATHS=' + json.dumps(menu_paths) + ';</script>\n  <script type="text/babel">', 1)

if len(result.splitlines()) >= 1000:
    raise RuntimeError("Keep the generated prototype below 1000 lines")
(root / "index.html").write_text(result)
print("Built index.html:", len(result.splitlines()), "lines")
