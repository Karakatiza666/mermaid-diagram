# mermaid-diagram

A [Roc](https://www.roc-lang.org) package that turns [Mermaid](https://mermaid.js.org) text into an SVG drawing.
It is pure Roc code: it needs no browser and no JavaScript, and it works with every platform.

| Kind | First line | Drawn by |
| --- | --- | --- |
| [Bar and line charts](#bar-and-line-charts) | `xychart`, `xychart-beta` | this package |
| [Pie charts](#pie-charts) | `pie` | this package |
| [Gantt charts](#gantt-charts) | `gantt` | this package |
| [Timelines](#timelines) | `timeline` | this package |
| [Flowcharts and four other diagrams](#flowcharts-and-other-diagrams) | `flowchart`, `graph`, `sequenceDiagram`, `erDiagram`, `classDiagram`, `stateDiagram`, `stateDiagram-v2` | the `mermaid` package of [roc-graph-layout](https://github.com/lukewilliamboswell/roc-graph-layout) by Luke Boswell |

The same text always gives the same drawing. The drawing does not depend on the date, the time zone or the language of the computer.

## Use it

There is no release yet. Clone the repository and name the package by its path:

```roc
app [main!] {
	cli: platform "https://github.com/roc-lang/basic-cli/releases/download/0.29.0/9WyaGWRAjfxQYBS6Q1BkXR3F1mauDvLUzQDaQmLVAWWC.tar.zst",
	diagram: "../mermaid-diagram/package/main.roc",
}

import diagram.Diagram
```

```roc
match Diagram.svg("pie\n \"Cats\" : 3\n \"Dogs\" : 5\n") {
	Ok(svg) => svg # "<svg xmlns=..."
	Err(messages) => Str.join_with(messages, "\n")
}
```

| Function | Type | What it gives |
| --- | --- | --- |
| `Diagram.svg` | `Str -> Try(Str, List(Str))` | The text of an SVG file, or the messages about what is wrong |
| `Diagram.draw` | `Str -> Try(Svg, List(Str))` | The same drawing as a tree, for a page that you build with your own HTML functions |
| `Diagram.locate` | `Str, Str -> Try({ line : U64, col : U64 }, [Unknown])` | The line and the column of a message of `draw` or `svg` |
| `Diagram.theme_names` | `List(Str)` | The names of the [colors](#colors) that a page can set |

The types of the tree are:

```roc
Attr : { name : Str, value : Str }
Element : { tag : Str, attrs : List(Attr), text : Str }
Svg : { attrs : List(Attr), children : List(Element) }
```

The tree has only `path`, `text` and `desc` elements. It has no `id`, no `<style>`, no link and no script.
When you write the tree yourself, escape the texts and the attribute values. `Diagram.svg` does this for you.

`examples/svg.roc` is a small program that draws files: `svg in.mmd out.svg`.

## Bar and line charts

![A bar chart with a line: sales revenue by month](tests/golden/xy-mermaid.svg)

```
xychart
    title "Sales Revenue"
    x-axis [jan, feb, mar]
    y-axis "Revenue (in $)" 4000 --> 11000
    bar [5000, 6000, 7500]
    line [5000, 6000, 7500]
```

Supported:

- `xychart` and `xychart-beta`, `vertical` and `horizontal`
- `title`
- `x-axis` with names or with a range, `y-axis` with a range, and a title for each axis
- several `bar` and `line` series in one chart, with names, which go into the legend
- a text for one value: `line [1, 2 "the best", 3]`

How it draws:

- Without a range for the y-axis, bars start at zero. When your range does not hold zero, bars start at the end of the axis that is nearer to zero.
- Several bar series stand side by side.
- A value outside the range makes the range larger. No value is cut.
- Names on the x-axis are level when each fits in three lines. If not, all names turn by 45 degrees, and then by 90 degrees. When there is still no room, only each second, third or later name is shown.
- Numbers on an axis have steps of 1, 2 or 5, times a power of ten. Large numbers are short: `5M`, `2B`.

## Pie charts

![A pie chart: pets](tests/golden/pie-pets.svg)

```
pie showData
    title Pets adopted by volunteers
    "Dogs" : 386
    "Cats" : 85
    "Rats" : 15
```

Supported: `showData`, `title`, and slices with a label in quotes and a number above zero.

How it draws:

- The percent of a slice is beside it. When many small slices are together, only the larger ones have a percent there. The legend has the percent of every slice.
- `showData` adds the value to the legend.
- Two slices with one label are an error. Mermaid keeps only the first one.

## Gantt charts

![A Gantt chart with four sections](tests/golden/gantt-mermaid.svg)

```
gantt
    title A plan
    excludes weekends
    section Design
    Draft  : done, d1, 2024-01-08, 3d
    Review : crit, after d1, 2d
    Ready  : milestone, 0d
```

Supported:

- `title`, `section`, `dateFormat`, `axisFormat`, `tickInterval`, `topAxis`
- `excludes`, `includes`, `weekend friday`, `weekday monday`, `inclusiveEndDates`
- the tags `done`, `active`, `crit`, `milestone` and `vert`
- a start as a date, as `after` with ids, or none
- an end as a date, as a length such as `3d`, or as `until` with ids
- `todayMarker off`

The states have a sign as well as a color: a tick for `done`, a triangle for `active`, a frame and `!` for `crit`.

Not supported, with an error:

- `todayMarker` with a style. A drawing does not know the current date. Use a task with the tag `vert` to mark a date.
- `click`
- a `dateFormat` without a year, except one that has only a time such as `HH:mm`. Its dates would depend on the current year.

A `%` in the text of a task stays. It does not start a comment. `%%` does.

## Timelines

![A timeline: history of social media](tests/golden/timeline-mermaid.svg)

```
timeline
    title History of Social Media Platform
    2002 : LinkedIn
    2004 : Facebook : Google
         : Orkut
```

Supported: `title`, `section`, `timeline LR`, `timeline TD`, periods with any number of events, and events on lines of their own.

Each section has a color. Without sections, each period has one.

## Flowcharts and other diagrams

![A flowchart: sign in](tests/golden/flowchart.svg)
![A sequence diagram: a browser and a server](tests/golden/sequence.svg)
![An entity relationship diagram: customers and orders](tests/golden/entity.svg)
![A class diagram: animals](tests/golden/class.svg)
![A state diagram: idle and working](tests/golden/state.svg)

The `mermaid` package of roc-graph-layout, version 0.5.0, reads and places these diagrams.
[Its documentation](https://github.com/lukewilliamboswell/roc-graph-layout) says what it supports.
This package writes them as a tree with colors that a page can set.

**Known fault.** With the pinned Roc compiler, a program built with `--opt=speed` or `--opt=size` can crash on a flowchart that joins the same nodes more than once.
A program built with `--opt=dev` does not have this fault. We did not see it with the other kinds of chart.

## For all charts of this package

These rules are for `xychart`, `pie`, `gantt` and `timeline`:

- `accTitle:` sets the name for screen readers, and `accDescr:` or `accDescr { ... }` the description.
- `%%` starts a comment.
- `<br>` starts a new line in a text. `#35;`, `#amp;` and `#colon;` write single characters.
- Long texts go on in a new line. No text is cut.

Not supported, with an error that names it:

- front matter (`---`) and directives (`%%{init: ...}%%`). So the options of Mermaid that are written there do not work. Examples are `showDataLabel`, `showLegend`, `labelRotation`, `plotColorPalette`, `donutHole`, `legendPosition`, `highlightSlice`, `textPosition`, `displayMode: compact`, `disableMulticolor` and `theme`.
- HTML in a text, other than `<br>`
- all other kinds of diagram, such as `mindmap`

The syntax is that of the Mermaid 13.0.0 documentation.

## Limits

A larger chart gives an error, so that a chart cannot take very much time or memory.

| What | Limit |
| --- | --- |
| The text of one chart | 200,000 bytes |
| One label or title | 500 bytes |
| Series in an XY chart | 16 |
| Values in a series | 1000 |
| Values with a text of their own, in one chart | 200 |
| Slices in a pie | 50 |
| Tasks in a Gantt chart | 300 |
| Steps on the axis from `tickInterval` | 1000 |
| Days that `excludes` can add to a task | 3660 days in all |
| Dates named in `excludes` and `includes` | 400 |
| Periods and events in a timeline | 100 and 500 |

The largest charts took about one second in our tests. These limits are not for flowcharts and the four other diagrams.

## Colors

A page sets the colors with CSS custom properties, on the drawing or on an element around it:

```css
figure {
  --mermaid-background: #162346;
  --mermaid-text: #eef8fb;
  --mermaid-line: #eef8fb;
  --mermaid-border: #eef8fb;
  --mermaid-node: #162346;
  --mermaid-group: #1f2e56;
}
```

| Property | What it colors | Default in charts |
| --- | --- | --- |
| `--mermaid-background` | the background, and thin borders between shapes | `#ffffff` |
| `--mermaid-text` | all text | `#28253d` |
| `--mermaid-line` | axes, grid lines, the line of a timeline | `#28253d` |
| `--mermaid-border` | outlines of boxes, frames of `crit` tasks | `#28253d` |
| `--mermaid-node` | the inside of boxes | `#ffffff` |
| `--mermaid-group` | the inside of a subgraph, section or event, and days off | `#f0f1f6` |
| `--mermaid-label` | the box behind the text of an edge, in flowcharts and similar diagrams | |
| `--mermaid-note` | the inside of a note, in sequence and state diagrams | |
| `--mermaid-series-1` to `--mermaid-series-8` | series, slices, tasks, sections and periods | see below |

| Series | Color | Contrast to white | to `#eef8fb` | to `#162346` |
| --- | --- | --- | --- | --- |
| 1 | `#1b8eec` | 3.43 | 3.18 | 4.50 |
| 2 | `#e55616` | 3.70 | 3.43 | 4.16 |
| 3 | `#8c5cad` | 4.94 | 4.58 | 3.12 |
| 4 | `#3f9a6f` | 3.46 | 3.21 | 4.45 |
| 5 | `#e243da` | 3.47 | 3.22 | 4.44 |
| 6 | `#b24f63` | 5.01 | 4.64 | 3.08 |
| 7 | `#675afa` | 4.75 | 4.40 | 3.24 |
| 8 | `#f24b8e` | 3.40 | 3.15 | 4.53 |

The default series colors work on a light and on a dark background. Neighbors differ with protanopia, deuteranopia and tritanopia, the three kinds of color blindness that we computed.
Not every pair of the eight does. So color is never the only sign:

- lines have four forms of marker
- the series after the eighth have the first colors again, but hollow shapes
- pie slices are in the legend in the order of the drawing

A program that shows SVG but does not know `var()` uses the default colors.

## Font

The texts are measured with the widths of the [Inter](https://rsms.me/inter/) typeface. The drawing names `Inter, sans-serif` and does not hold the font.
Give your page Inter as a web font. With another font, a text can be a little wider or narrower than its place.

## Development

The Roc compiler is the nightly in `.roc-version`. On Linux x86_64, `scripts/fetch-roc.sh` downloads it to `tools/roc/roc`.

```sh
tools/roc/roc check package/main.roc
tools/roc/roc test package/main.roc
tools/roc/roc build --opt=dev --output=.tmp/svg examples/svg.roc
tests/golden.sh .tmp/svg                       # draw tests/charts, compare with tests/golden
python3 -I tests/fuzz.py .tmp/svg .tmp/fuzz    # random charts, valid and broken
python3 -I tests/overlap.py CHROME Inter-Regular.ttf .tmp/fuzz/*.svg    # in Chromium: no text covers another or leaves the picture
tests/compare/run.sh BOINK_DIR FILE.mmd...     # the same drawings as packages/diagram of Boink
```

## License

[UPL-1.0](LICENSE). [NOTICE](NOTICE) names the work of others in this package.
