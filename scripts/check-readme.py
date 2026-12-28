#!/usr/bin/env python3
"""Check the showcase of README.md.

- Each ```mermaid block is the text of one tests/charts/show-*.mmd, and each of those files is in
  the README once. tests/golden.sh then shows that the package draws every block.
- Each supported kind has a block, and each block has its golden drawing.
- No picture in the README, and no other block that holds the text of a chart: every diagram is
  a ```mermaid block.
- Each link to a heading has its heading.

Usage: python3 -I scripts/check-readme.py
"""
import pathlib
import re
import sys

root = pathlib.Path(__file__).resolve().parent.parent

# The first line of each supported kind, as a regular expression.
KINDS = {
    "bar and line chart": r"xychart(-beta)?",
    "horizontal chart": r"xychart(-beta)? horizontal",
    "pie chart": r"pie( .*)?",
    "Gantt chart": r"gantt",
    "timeline": r"timeline( LR)?",
    "timeline from top to bottom": r"timeline TD",
    "flowchart": r"(flowchart|graph) .*",
    "sequence diagram": r"sequenceDiagram",
    "entity relationship diagram": r"erDiagram",
    "class diagram": r"classDiagram",
    "state diagram": r"stateDiagram(-v2)?",
}
KEYWORDS = {"xychart", "xychart-beta", "pie", "gantt", "timeline", "flowchart", "graph", "sequenceDiagram", "erDiagram", "classDiagram", "stateDiagram", "stateDiagram-v2"}

wrong = []
text = (root / "README.md").read_text()

# The blocks: (info string, content). Everything else is prose.
blocks, prose, inside = [], [], None
for line in text.split("\n"):
    fence = re.match(r"\s*(`{3,}|~{3,})\s*(.*)$", line)
    if inside is None:
        if fence:
            inside = (fence[1], fence[2].strip(), [])
        else:
            prose.append(line)
    elif fence and fence[2] == "" and fence[1][0] == inside[0][0] and len(fence[1]) >= len(inside[0]):
        blocks.append((inside[1], "".join(l + "\n" for l in inside[2])))
        inside = None
    else:
        inside[2].append(line)
if inside is not None:
    wrong.append("a block has no end")
prose = "\n".join(prose)

if re.search(r"!\[|<img|<picture|<svg", prose, re.I):
    wrong.append("the README has a picture: show a diagram as a ```mermaid block")

files = {f.read_text(): f.stem for f in sorted((root / "tests/charts").glob("show-*.mmd"))}
shown = []
for info, content in blocks:
    first = next((l.strip() for l in content.split("\n") if l.strip()), "")
    if info == "mermaid":
        if content in files:
            shown.append(files[content])
        else:
            wrong.append(f"a ```mermaid block is not the text of a tests/charts/show-*.mmd: {first}")
    elif first and first.split()[0] in KEYWORDS:
        wrong.append(f"a ```{info} block holds a chart, not a ```mermaid block: {first}")

for content, name in files.items():
    if shown.count(name) != 1:
        wrong.append(f"tests/charts/{name}.mmd is in the README {shown.count(name)} times, not once")
    if not (root / "tests/golden" / f"{name}.svg").is_file():
        wrong.append(f"tests/golden/{name}.svg does not exist")

firsts = [content.split("\n")[0].strip() for info, content in blocks if info == "mermaid"]
for kind, pattern in KINDS.items():
    if not any(re.fullmatch(pattern, first) for first in firsts):
        wrong.append(f"no ```mermaid block for: {kind}")

anchors = {re.sub(r"[^\w\- ]", "", title.lower()).replace(" ", "-") for title in re.findall(r"^#+ (.+)$", prose, re.M)}
for target in re.findall(r"\]\(#([^)]*)\)", prose):
    if target not in anchors:
        wrong.append(f"no heading for the link #{target}")

if wrong:
    sys.exit("\n".join(f"check-readme.py: {w}" for w in wrong))
print(f"ok   README.md: {len(shown)} diagrams of {len(KINDS)} kinds")
