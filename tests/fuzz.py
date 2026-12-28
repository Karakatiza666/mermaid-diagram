#!/usr/bin/env python3
"""Draw random charts, valid ones and broken ones.

A valid chart must draw, or be over one of the two limits that its text does not show. A broken one must draw or give messages, each with its place. Nothing
may crash, and an SVG must be well-formed and hold only the elements and attributes that the
README names.

Usage: python3 -I tests/fuzz.py DRAW_PROGRAM OUT_DIR [COUNT [SEED]]
DRAW_PROGRAM is examples/svg.roc, built. The SVGs stay in OUT_DIR, for tests/overlap.py.
"""
import pathlib
import random
import re
import subprocess
import sys
import xml.etree.ElementTree as ET

program, out = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2])
count = int(sys.argv[3]) if len(sys.argv) > 3 else 400
rnd = random.Random(int(sys.argv[4]) if len(sys.argv) > 4 else 1)
WORDS = ["a", "Q1", "sales", "Revenue", "the", "international", "Größe", "数据", "😀", "of", "2024", "x+y", "#amp;", "Donaudampfschifffahrtsgesellschaft", "m&m", "<br>", "50%"]


def words(most=6):
    return " ".join(rnd.choice(WORDS) for _ in range(rnd.randint(1, most))).strip("<br> ") or "w"


def number(kind):
    if kind == "tiny":
        return f"{rnd.uniform(-1, 1):.15f}"
    if kind == "huge":
        return str(rnd.randint(-10**24, 10**24))
    if kind == "flat":
        return "7"
    if kind == "near":
        return f"{10**9 + rnd.random():.3f}"
    if kind == "bars":
        return str(rnd.randint(0, 100))
    return f"{rnd.uniform(-500, 1500):.2f}"


def xychart():
    n = rnd.choice([1, 2, 3, 5, 8, 12, 30, 90, 300])
    kind = rnd.choice(["tiny", "huge", "flat", "near", "bars", "plain"])
    lines = [rnd.choice(["xychart", "xychart-beta"]) + rnd.choice(["", " horizontal", " vertical"])]
    if rnd.random() < 0.7:
        lines.append(f'title "{words(20)}"')
    axis = rnd.choice(["none", "names", "names", "range", "title"])
    if axis == "names":
        lines.append(f'x-axis "{words()}" [' + ", ".join(f'"{words(rnd.choice([1, 1, 4]))}"' for _ in range(n)) + "]")
    elif axis == "range":
        lines.append(f"x-axis {rnd.randint(-50, 50)} --> {rnd.randint(51, 5000)}")
    elif axis == "title":
        lines.append(f'x-axis "{words()}"')
    if rnd.random() < 0.5:
        lines.append(f'y-axis "{words()}"' + (f" {rnd.randint(-900, 0)} --> {rnd.randint(1, 900)}" if rnd.random() < 0.5 else ""))
    for _ in range(rnd.choice([1, 1, 2, 3, 6, 16])):
        name = f' "{words(3)}"' if rnd.random() < 0.7 else ""
        label = lambda: f' "{words(3)}"' if rnd.random() < 0.3 and n <= 12 else ""
        lines.append(rnd.choice(["bar", "line"]) + name + " [" + ", ".join(number(kind) + label() for _ in range(n)) + "]")
    return lines


def pie():
    lines = ["pie" + rnd.choice(["", " showData"])]
    if rnd.random() < 0.7:
        lines.append("title " + words(20))
    for i in range(rnd.choice([1, 2, 3, 7, 9, 20, 50])):
        value = rnd.choice([rnd.randint(1, 9), rnd.randint(1, 10**6), round(rnd.random() + 0.001, 3)])
        lines.append(f'"{i} {words(rnd.choice([1, 3, 15]))}" : {value}')
    return lines


def gantt():
    times = rnd.random() < 0.3
    lines = ["gantt", "dateFormat " + ("HH:mm" if times else "YYYY-MM-DD")]
    if rnd.random() < 0.7:
        lines.append("title " + words(20))
    if rnd.random() < 0.3:
        lines.append("topAxis")
    if rnd.random() < 0.4 and not times:
        lines.append("excludes weekends" + rnd.choice(["", " 2024-05-01", ", friday"]))
    if rnd.random() < 0.3:
        lines.append("axisFormat " + rnd.choice(["%Y-%m-%d", "%A %d %B", "W%W", "%c"]))
    if rnd.random() < 0.3:
        lines.append("tickInterval " + rnd.choice(["1day", "1week", "2month"]))
    unit = ["m", "h"] if times else rnd.choice([["d"], ["h", "d"], ["d", "w", "M"], ["ms", "s"], ["y"]])
    for i in range(rnd.choice([1, 2, 5, 15, 40])):
        if rnd.random() < 0.2:
            lines.append("section " + words())
        tags = "".join(t + ", " for t in ["crit", rnd.choice(["done", "active"]), rnd.choice(["milestone", "vert"])] if rnd.random() < 0.2)
        start = rnd.choice(["", f"after t{rnd.randrange(i)}, " if i else "", "17:30, " if times else "2024-04-%02d, " % rnd.randint(1, 30)])
        if i == 0:
            start = "09:15, " if times else "2024-04-03, "
        lines.append(f"{words()} : {tags}" + (f"t{i}, {start or 'after t0, '}" if i else f"t0, {start}") + f"{rnd.randint(0, 40)}{rnd.choice(unit)}")
    return lines


def timeline():
    lines = ["timeline" + rnd.choice(["", " LR", " TD"])]
    if rnd.random() < 0.7:
        lines.append("title " + words(20))
    for _ in range(rnd.choice([1, 2, 4, 12])):
        if rnd.random() < 0.3:
            lines.append("section " + words(8))
        lines.append(words(4).replace(":", "") + "".join(" : " + words(20) for _ in range(rnd.randint(0, 4))))
    return lines


def broken(text):
    for _ in range(rnd.randint(1, 4)):
        at = rnd.randrange(len(text) + 1)
        text = rnd.choice([
            lambda: text[:at] + text[at + rnd.randint(1, 9):],
            lambda: text[:at] + rnd.choice(list('"[]:,;#%<>{}\\\n-') + ["-->", "%%", "after ", "é", "数", "\t", "\r\n", "\x01", "999999999999"]) + text[at:],
            lambda: text[:at],
            lambda: text + text[at:],
        ])()
    return text


ATTRS = set("d fill stroke stroke-width opacity x y font-family font-size font-weight text-anchor transform style".split())
STYLE = re.compile(r"--mermaid:themed(;(fill|stroke):var\(--mermaid-[a-z0-9-]+,#[0-9a-f]{6}\))+")


def check_svg(path):
    root = ET.parse(path).getroot()
    for e in root:
        tag = e.tag.split("}")[1]
        assert tag in ("path", "text", "desc"), tag
        assert set(e.attrib) <= ATTRS, e.attrib
        assert tag == "desc" or STYLE.fullmatch(e.get("style", "")), e.get("style")
        assert not re.search("nan|inf", " ".join(v for k, v in e.attrib.items() if k in ("d", "x", "y")), re.I)


out.mkdir(parents=True, exist_ok=True)
for old in out.glob("*.*"):
    old.unlink()
drawn = refused = 0
wrong = []
for i in range(count):
    is_valid = i % 2 == 0
    kind = rnd.choice([xychart, pie, gantt, timeline])
    text = "\n ".join(kind()) + "\n"
    source = out / f"{i:04}-{kind.__name__}.mmd"
    source.write_text(text if is_valid else broken(text), newline="")
    target = source.with_suffix(".svg")
    try:
        done = subprocess.run([program, source, target], capture_output=True, text=True, timeout=20)
    except subprocess.TimeoutExpired:
        wrong.append(f"{source}: no end after 20 s")
        continue
    lines = done.stderr.strip().splitlines()
    placed = lines and all(re.match(re.escape(str(source)) + r":\d+:\d+: .", line) for line in lines)
    if done.returncode == 0 and target.exists():
        drawn += 1
        try:
            check_svg(target)
        except (AssertionError, ET.ParseError) as error:
            wrong.append(f"{source}: {error!r}")
    elif done.returncode == 1 and is_valid and placed and all(re.search("3660 days|1000 steps", line) for line in lines):
        refused += 1
    elif done.returncode == 1 and not is_valid and (placed or "diagram type" in done.stderr or "`flowchart`" in done.stderr or "no diagram" in done.stderr or "not valid" in done.stderr):
        refused += 1
    else:
        wrong.append(f"{source}: exit {done.returncode}: {done.stderr[:300]}")
print(f"{count} charts: {drawn} drawn, {refused} refused with messages, {len(wrong)} wrong")
print("\n".join(wrong[:20]))
sys.exit(1 if wrong else 0)
