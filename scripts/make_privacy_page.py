#!/usr/bin/env python3
"""Builds docs/privacy.html from the in-app policy (PrivacyPolicyView.swift),
so the web version App Store Connect links to always matches the app.

Run from the repo root after editing the policy:
    python3 scripts/make_privacy_page.py
"""
import html
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "cis-ShareAble-swift/ShareableApp/Views/Settings/PrivacyPolicyView.swift"
OUT = ROOT / "docs/privacy.html"

swift = SRC.read_text(encoding="utf-8")
last_updated = re.search(r'lastUpdated:\s*"([^"]+)"', swift).group(1)

# Each LegalSection(heading: nil | "…", body: "…" | """…""")
section_re = re.compile(
    r'LegalSection\(\s*heading:\s*(nil|"(?P<h>[^"]*)")\s*,\s*body:\s*'
    r'(?:"""\n(?P<multi>.*?)\n\s*"""|"(?P<single>(?:[^"\\]|\\.)*)")\s*\)',
    re.S,
)

def has_cjk(text):
    return re.search(r"[一-鿿]", text) is not None

def render_body(text):
    lines = [l.strip() for l in text.replace("\\n", "\n").splitlines() if l.strip()]
    out, bullets = [], []

    def flush():
        if bullets:
            out.append("<ul>" + "".join(bullets) + "</ul>")
            bullets.clear()

    for line in lines:
        lang = ' lang="zh-Hant"' if has_cjk(line) else ""
        esc = html.escape(line)
        esc = esc.replace("shareable@cis.edu.hk",
                          '<a href="mailto:shareable@cis.edu.hk">shareable@cis.edu.hk</a>')
        if line.startswith("• "):
            bullets.append(f"<li{lang}>{esc[2:]}</li>")
        elif re.match(r"^\d+\.\d+ ", line):
            flush()
            out.append(f"<h3>{esc}</h3>")
        else:
            flush()
            out.append(f"<p{lang}>{esc}</p>")
    flush()
    return "\n".join(out)

parts = []
for m in section_re.finditer(swift):
    body = m.group("multi") if m.group("multi") is not None else m.group("single")
    heading = m.group("h")
    block = f"<h2>{html.escape(heading)}</h2>\n" if heading else ""
    parts.append(f"<section>\n{block}{render_body(body)}\n</section>")

if len(parts) < 5:
    raise SystemExit(f"Only found {len(parts)} sections; has PrivacyPolicyView changed shape?")

page = f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Privacy Policy · 隱私權政策 — CIS Shareable</title>
<link rel="stylesheet" href="style.css">
</head>
<body>
<header>
  <a class="brand" href="./">CIS Shareable</a>
  <nav><a href="./">Support · 支援</a><a href="privacy.html" aria-current="page">Privacy · 私隱</a></nav>
</header>
<main>
<h1>Privacy Policy <span lang="zh-Hant">隱私權政策</span></h1>
<p class="updated">Last updated · 最後更新：{html.escape(last_updated)}</p>
{chr(10).join(parts)}
</main>
<footer>Questions? · 如有疑問：<a href="mailto:shareable@cis.edu.hk">shareable@cis.edu.hk</a></footer>
</body>
</html>
"""
OUT.write_text(page, encoding="utf-8")
print(f"Wrote {OUT.relative_to(ROOT)} ({len(parts)} sections)")
