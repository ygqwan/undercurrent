#!/usr/bin/env python3
"""Build a single HTML file with all local prototype sources embedded."""
from pathlib import Path
import re

root = Path(__file__).resolve().parent
template = (root / "template.html").read_text().replace("一级菜单", "首次使用引导")
tweaks = (root / "tweaks-panel.jsx").read_text()
export = re.search(r"Object\.assign\(window,\s*\{[^}]+\}\);", tweaks, re.S)
if export is None:
    raise RuntimeError("Cannot find reusable prototype controls")
sources = [(root / "macos-window.jsx").read_text(), tweaks[:export.end()], (root / "app.jsx").read_text()]
script = "\n".join(line for source in sources for line in source.splitlines() if line.strip() and not line.lstrip().startswith("//"))
script = script.replace("</script", "<\\/script")
result = template.replace('<link rel="stylesheet" href="styles.css">', '<style>\n' + (root / "styles.css").read_text() + '\n</style>')
start = result.index('  <script type="text/babel" src="macos-window.jsx">')
end = result.index('</script>', result.index('  <script type="text/babel" src="app.jsx">')) + len('</script>')
result = result[:start] + '  <script type="text/babel">\n' + script + '\n  </script>' + result[end:]
if len(result.splitlines()) >= 1000:
    raise RuntimeError("Keep the prototype below 1000 lines")
(root / "index.html").write_text(result)
print("Built index.html:", len(result.splitlines()), "lines")
