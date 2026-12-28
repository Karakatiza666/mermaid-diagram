# mermaid-diagram

A [Roc](https://www.roc-lang.org) package that turns [Mermaid](https://mermaid.js.org) text into an SVG drawing.
It is pure Roc code: it needs no browser and no JavaScript, and it works with every platform.

This page is also the showcase of the package: on [roc-talon.org](https://roc-talon.org/packages/Karakatiza666/mermaid-diagram) the diagrams on it are drawn by this package.
GitHub draws them with Mermaid's own JavaScript.

| Kind | First line | Drawn by |
| --- | --- | --- |
| [Bar and line charts](#bar-and-line-charts) | `xychart`, `xychart-beta` | this package |
| [Pie charts](#pie-charts) | `pie` | this package |
| [Gantt charts](#gantt-charts) | `gantt` | this package |
| [Timelines](#timelines) | `timeline` | this package |
| [Flowcharts and four other diagrams](#flowcharts-and-other-diagrams) | `flowchart`, `graph`, `sequenceDiagram`, `erDiagram`, `classDiagram`, `stateDiagram`, `stateDiagram-v2` | the `mermaid` package of [roc-graph-layout](https://github.com/lukewilliamboswell/roc-graph-layout) by Luke Boswell |

The same text always gives the same drawing. The drawing does not depend on the date, the time zone or the language of the computer.

## Install

With [Talon](https://roc-talon.org):

```sh
tln add Karakatiza666/mermaid-diagram
```

Or write the header line yourself:

```roc
mermaid_diagram: "https://github.com/Karakatiza666/mermaid-diagram/releases/download/0.1.0/4RQWjKSuKd72zm5oDcRgzjdtP1n1aZjM5f6ggGHtQVj9.tar.zst",
```

## Showcase

Each block below is Mermaid text of one of the supported kinds.
The drawings of this package for the same text are SVG files in [tests/golden](tests/golden), with names that start with `show-`.

### Bar and line chart

```mermaid
xychart-beta
    title "Cups of coffee sold"
    x-axis [Jan, Feb, Mar, Apr, May, Jun, Jul, Aug, Sep, Oct, Nov, Dec]
    y-axis "Cups" 0 --> 6000
    bar "This year" [4200, 4500, 4100, 3600, 3100, 2700, 2500, 2800, 3700, 4600, 5200, 5700]
    line "Last year" [3500, 3800, 3600, 3200, 2600, 2300, 2100, 2200, 3000, 3800, 4400, 5000]
```

### Horizontal bar chart

```mermaid
xychart-beta horizontal
    title "Minutes to get to work"
    x-axis [Walk, Bicycle, "Tram and train", Bus, Car]
    y-axis "Minutes" 0 --> 50
    bar [42, 18, 27, 34, 23]
```

### Pie chart

```mermaid
pie showData
    title Where the hours of a release go
    "Writing code" : 42
    "Tests" : 27
    "Review" : 14
    "Documentation" : 11
    "Release" : 6
```

### Gantt chart

```mermaid
gantt
    title A new website in five weeks
    dateFormat YYYY-MM-DD
    axisFormat %d %b
    tickInterval 1week
    weekday monday
    excludes weekends
    section Design
    Interviews        :done, research, 2026-03-02, 4d
    Page layouts      :done, layouts, after research, 5d
    section Build
    Pages             :active, pages, after layouts, 8d
    Search            :search, after layouts, 5d
    Accessibility     :crit, access, after search, 4d
    section Launch
    Test with readers :crit, trial, after pages, 4d
    Go live           :milestone, after trial, 0d
```

### Timeline

```mermaid
timeline
    title People and machines in space
    section First flights
        1957 : Sputnik 1
        1961 : Yuri Gagarin orbits the Earth
        1969 : Apollo 11 lands on the Moon
    section Since then
        1971 : Salyut 1, the first space station
        1990 : Hubble telescope
        1998 : International Space Station
```

### Timeline from top to bottom

```mermaid
timeline TD
    title A year of tomatoes
    section Spring
        March : Sow the seeds indoors
        April : Move the plants into larger pots
        May : Plant them outside : Tie them to canes
    section Summer
        June : Water and feed : Remove side shoots
        August : First harvest
```

### Flowchart

```mermaid
flowchart TD
    Order([Order received]) --> Stock{In stock?}
    Stock -->|yes| Pay[Take payment]
    Stock -->|no| Wait[Order from supplier]
    Wait --> Pay
    subgraph warehouse [Warehouse]
        Pack[Pack the box] --> Ship[Hand to courier]
    end
    Pay --> Pack
    Ship --> Done([Delivered])
```

### Sequence diagram

```mermaid
sequenceDiagram
    autonumber
    actor User
    participant App
    participant API
    participant DB as Database
    User->>App: Sign in
    App->>API: POST /session
    API->>DB: Find the account
    DB-->>API: Account
    alt password is right
        API-->>App: 201 with a token
        App-->>User: Show the start page
    else password is wrong
        API-->>App: 401
        App-->>User: Ask again
    end
    Note over App,API: The token ends after one day
```

### Entity relationship diagram

```mermaid
erDiagram
    CUSTOMER ||--o{ ORDER : places
    ORDER ||--|{ LINE_ITEM : contains
    PRODUCT ||--o{ LINE_ITEM : "appears in"
    CATEGORY ||--o{ PRODUCT : groups
    CUSTOMER {
        int id PK
        string name
        string email UK
    }
    ORDER {
        int id PK
        int customer_id FK
        date placed
    }
    LINE_ITEM {
        int order_id FK
        int product_id FK
        int quantity
    }
    PRODUCT {
        int id PK
        string title
        decimal price
    }
```

### Class diagram

```mermaid
classDiagram
    class Shape {
        <<interface>>
        +area() float
        +draw()
    }
    class Circle {
        +float radius
        +area() float
    }
    class Rectangle {
        +float width
        +float height
        +area() float
    }
    class Canvas {
        +add(shape)
        +render()
    }
    Shape <|.. Circle
    Shape <|.. Rectangle
    Canvas "1" o-- "*" Shape : holds
```

### State diagram

```mermaid
stateDiagram-v2
    [*] --> Draft
    Draft --> Review : submit
    Review --> Draft : changes wanted
    Review --> Approved : accept
    Approved --> Published : publish
    Published --> Archived : retire
    Archived --> [*]
```

## Use it

An app with the package draws a chart like this:

```roc
app [main!] {
	cli: platform "https://github.com/roc-lang/basic-cli/releases/download/0.29.0/9WyaGWRAjfxQYBS6Q1BkXR3F1mauDvLUzQDaQmLVAWWC.tar.zst",
	mermaid_diagram: "https://github.com/Karakatiza666/mermaid-diagram/releases/download/0.1.0/4RQWjKSuKd72zm5oDcRgzjdtP1n1aZjM5f6ggGHtQVj9.tar.zst",
}

import mermaid_diagram.Diagram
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

Supported: `showData`, `title`, and slices with a label in quotes and a number above zero.

How it draws:

- The percent of a slice is beside it. When many small slices are together, only the larger ones have a percent there. The legend has the percent of every slice.
- `showData` adds the value to the legend.
- Two slices with one label are an error. Mermaid keeps only the first one.

## Gantt charts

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

Supported: `title`, `section`, `timeline LR`, `timeline TD`, periods with any number of events, and events on lines of their own.

Each section has a color. Without sections, each period has one.

## Flowcharts and other diagrams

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
python3 -I scripts/check-readme.py             # the diagrams of this file are tests/charts/show-*.mmd
python3 -I tests/fuzz.py .tmp/svg .tmp/fuzz    # random charts, valid and broken
python3 -I tests/overlap.py CHROME Inter-Regular.ttf .tmp/fuzz/*.svg    # in Chromium: no text covers another or leaves the picture
tests/compare/run.sh BOINK_DIR FILE.mmd...     # the same drawings as packages/diagram of Boink
ROC=tools/roc/roc scripts/release.sh VERSION   # the bundle of a release, in dist/VERSION
```

## License

[UPL-1.0](LICENSE). [NOTICE](NOTICE) names the work of others in this package.
