#!/usr/bin/env python3
"""Convierte docs/informe.md en docs/informe.html con estilo de impresión A4."""
import pathlib
import sys

try:
    import markdown
except ImportError:
    sys.exit("Falta el paquete markdown: pip install markdown")

ROOT = pathlib.Path(__file__).resolve().parent
md_path = ROOT / "informe.md"
html_path = ROOT / "informe.html"

body = markdown.markdown(
    md_path.read_text(encoding="utf-8"),
    extensions=["tables", "fenced_code", "sane_lists", "toc"],
)

CSS = """
@page { size: A4; margin: 13mm 13mm 15mm 13mm; }
* { box-sizing: border-box; }
body {
  font-family: "Segoe UI", Arial, sans-serif;
  font-size: 9.6pt; line-height: 1.45; color: #1d2b43; margin: 0;
}
h1 { font-size: 19pt; color: #0b2a4a; margin: 0 0 4px; line-height: 1.15; }
h2 { font-size: 13pt; color: #0b2a4a; margin: 16px 0 6px; border-bottom: 2px solid #45d6a8; padding-bottom: 3px; page-break-after: avoid; }
h3 { font-size: 10.5pt; color: #123a63; margin: 12px 0 4px; page-break-after: avoid; }
h4 { font-size: 9.8pt; margin: 10px 0 4px; }
p { margin: 5px 0; text-align: justify; }
ul, ol { margin: 5px 0 5px 18px; padding: 0; }
li { margin: 2px 0; }
code { font-family: Consolas, monospace; font-size: 8.6pt; background: #eef2f8; padding: 1px 4px; border-radius: 3px; }
pre { background: #0f1b2e; color: #dbe7ff; padding: 8px 10px; border-radius: 6px; font-size: 8pt; line-height: 1.35; overflow-x: auto; white-space: pre-wrap; page-break-inside: avoid; }
pre code { background: none; color: inherit; padding: 0; }
table { width: 100%; border-collapse: collapse; margin: 7px 0; font-size: 8.7pt; page-break-inside: avoid; }
th { background: #0b2a4a; color: #fff; text-align: left; padding: 5px 7px; }
td { border: 1px solid #d5deeb; padding: 4px 7px; vertical-align: top; }
tr:nth-child(even) td { background: #f5f8fc; }
img { max-width: 100%; max-height: 86mm; display: block; margin: 6px auto; border: 1px solid #d5deeb; border-radius: 6px; page-break-inside: avoid; }
em { color: #4d5f7a; }
hr { border: 0; border-top: 1px solid #d5deeb; margin: 12px 0; }
blockquote { margin: 8px 0; padding: 6px 10px; background: #fff8e6; border-left: 4px solid #d99a2b; }
h2 + p, h3 + p { margin-top: 3px; }
.pagebreak { page-break-before: always; }
"""

html = f"""<!doctype html>
<html lang="es"><head><meta charset="utf-8">
<title>Informe AP7 · Andes Market</title>
<style>{CSS}</style></head>
<body>
{body}
</body></html>
"""

html_path.write_text(html, encoding="utf-8")
print(f"Generado {html_path}")
