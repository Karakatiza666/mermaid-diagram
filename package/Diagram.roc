## A Mermaid diagram as an SVG element tree, or as SVG text. The tree holds only `svg`, `desc`,
## `path` and `text` elements, and no `id`, `style` element, link or handler. The only strings
## from the source are label texts, the name and the description, so a writer escapes text and
## attribute values as usual.
##
## A page sets the colors of a diagram with the CSS custom properties `--mermaid-<name>`
## (`theme_names`). `fill` and `stroke` keep the color that applies when a property is not set,
## and `style` has `var(--mermaid-<name>,<that color>)`. A color that the source sets has no
## `style`.
import mermaid.Mermaid
import Canvas
import Charts
import Graph
import Source
import Tree

Diagram :: [].{

	Attr : Tree.Attr

	## A child of the `svg` element: `path`, `text` or `desc`. `text` is its text content.
	Element : Tree.Element

	## The `svg` element: its attributes and its children, in paint order.
	Svg : Tree.Svg

	## The names of the colors that a page can set, as `--mermaid-<name>`.
	theme_names : List(Str)
	theme_names = Graph.theme_names.concat(Canvas.series_names)

	## The diagram of `source`, or what is wrong with it (one message or more).
	##
	## `accTitle:` sets the name of the diagram (`aria-label`, else its kind and its title) and `accDescr:`
	## or `accDescr { ... }` its description (a `desc` element).
	draw : Str -> Try(Svg, List(Str))
	draw = |source|
		match Charts.kind(source) {
			Ok(kind) => Charts.draw(kind, source).map_err(messages)
			Err(_) => Graph.draw(source)
		}

	## The diagram of `source` as the text of an SVG document.
	svg : Str -> Try(Str, List(Str))
	svg = |source| Diagram.draw(source).map_ok(Tree.document)

	## The line and the column (1-based, in bytes) of `text`, a message of `draw(source)`, or
	## `Err(Unknown)` when no line is known to be its cause.
	locate : Str, Str -> Try({ line : U64, col : U64 }, [Unknown])
	locate = |source, text|
		match Charts.kind(source) {
			Ok(kind) => {
				faults = Charts.draw(kind, source).err_or([])
				found = faults.find_first(|f| f.text == text).map_err(|_| Unknown)?
				Ok({ line: found.line, col: found.col })
			}
			Err(_) => Graph.locate(source, text)
		}
}

## The texts of the faults. Equal texts are one message.
messages : List(Source.Fault) -> List(Str)
messages = |faults| faults.fold([], |acc, f| if (acc.contains(f.text)) acc else acc.append(f.text))

## One of each supported kind draws, with its name; no `id` in any of them, so two on a
## page do not clash.
expect [
	("flowchart LR\n A --> B\n", "Flowchart"),
	("sequenceDiagram\n A->>B: Hi\n", "Sequence diagram"),
	("erDiagram\n A ||--o{ B : has\n", "Entity relationship diagram"),
	("classDiagram\n A <|-- B\n", "Class diagram"),
	("stateDiagram-v2\n [*] --> Idle\n", "State diagram"),
].all(
	|(source, name)|
		match Diagram.draw(source) {
			Ok(svg) =>
				svg.attrs.contains(Tree.attr("aria-label", name))
					and svg.children.any(|e| e.tag == "text")
					and svg.children.all(|e| (e.tag == "path" or e.tag == "text") and !e.attrs.any(|a| a.name == "id"))
			Err(_) => Bool.False
		},
)

expect
	match Diagram.draw("flowchart TD\n accTitle: Sign in\n accDescr {\n  The user\n  signs in.\n }\n A --> B\n") {
		Ok(svg) => svg.attrs.contains(Tree.attr("aria-label", "Sign in")) and svg.children.first() == Ok({ tag: "desc", attrs: [], text: "The user signs in." })
		Err(_) => Bool.False
	}

## The text is that of the `mermaid` package's own SVG writer, element by element.
expect {
	source = "flowchart LR\n A[\"a & {c} < d\"] -->|yes| B{Choice}\n subgraph s [Group]\n  C((x)) -.-> D[(db)]\n end\n"
	unstyled = |line| {
		match line.split_first(" style=\"--mermaid:themed") {
			Ok({ before, after }) => "${before}${(after.split_first("\"") ?? { before: "", after: "" }).after}"
			Err(_) => line
		}
	}
	elements = |text| text.trim().split_on("\n").drop_first(1).drop_last(1)
	match (Diagram.svg(source), Mermaid.svg(source)) {
		(Ok(own), Ok(theirs)) => elements(own).map(unstyled) == elements(theirs) and !elements(own).is_empty()
		_ => Bool.False
	}
}

expect Diagram.draw("flowchart TD\n accDescr {\n A --> B\n") == Err(["`accDescr {` has no `}`."])
expect Diagram.locate("flowchart TD\n accDescr {\n A --> B\n", "`accDescr {` has no `}`.") == Ok({ line: 2, col: 2 })
expect Diagram.draw("flowchart TD\n accDescr { a } A --> B\n") == Err(["Text after the `}` of `accDescr`: put it on the next line."])
expect Diagram.draw("flowchart TD\n accDescr {\n a\n } A --> B\n") == Err(["Text after the `}` of `accDescr`: put it on the next line."])

## An open block before the bad line does not take its place.
expect {
	source = "flowchart TD\n subgraph s\n  A --> B\n end\n C[unfinished\n"
	match Diagram.draw(source) {
		Err([m, ..]) => Diagram.locate(source, m) == Ok({ line: 5, col: 2 })
		_ => Bool.False
	}
}

## With two bad lines no single line is the cause: the line is not known.
expect {
	source = "flowchart TD\n C[unfinished\n D[unfinished\n"
	match Diagram.draw(source) {
		Err([m, ..]) => Diagram.locate(source, m) == Err(Unknown)
		_ => Bool.False
	}
}

## A kind that is not drawn, and front matter.
expect Diagram.draw("mindmap\n") == Err(["Not supported: diagram type: mindmap."])
expect Diagram.draw("---\ntitle: A\n---\npie\n \"a\" : 1\n") == Err(["Not supported: front matter."])
expect Diagram.locate("\nmindmap\n", "Not supported: diagram type: mindmap.") == Ok({ line: 2, col: 1 })

expect Diagram.draw("") == Err(["The block has no diagram."])
expect Diagram.draw("\n%% a comment\n") == Err(["The block has no diagram."])
expect Diagram.draw("%%{init: {}}%%\nsequenceDiagram\n A->>B: Hi\n") == Err(["A `%%{...}%%` directive is not supported: remove it."])
expect Diagram.locate("\n%%{init: {}}%%\nsequenceDiagram\n", "A `%%{...}%%` directive is not supported: remove it.") == Ok({ line: 2, col: 1 })

value_of : List(Diagram.Attr), Str -> Str
value_of = |attrs, name| attrs.fold("", |acc, a| if (a.name == name) a.value else acc)

## The `style` of each element of the diagram of `source`, `""` for none; `[]` for no diagram.
styles : Str -> List(Str)
styles = |source|
	match Diagram.draw(source) {
		Ok(svg) => svg.children.map(|e| value_of(e.attrs, "style"))
		Err(_) => []
	}

## Each drawn color of an element that has no color of the source has its `var()`, with the
## color of the attribute as the fallback.
all_themed : Str -> Bool
all_themed = |source|
	match Diagram.draw(source) {
		Ok(svg) =>
			!svg.children.is_empty() and svg.children.all(
				|e| {
					style = value_of(e.attrs, "style")
					style.starts_with("--mermaid:themed;") and ["fill", "stroke"].all(
						|property| {
							drawn = value_of(e.attrs, property)
							if drawn == "" or drawn == "none" {
								!style.contains(";${property}:")
							} else {
								Diagram.theme_names.any(|n| style.contains(";${property}:var(--mermaid-${n},${drawn})"))
							}
						},
					)
				},
			)
		Err(_) => Bool.False
	}

## One source of each kind, with the parts that have colors of their own.
kinds_with_parts : List(Str)
kinds_with_parts = [
	"flowchart TD\n A[Start] -->|yes| B{Choice}\n B -.-> C((x))\n B ==> D[(db)]\n subgraph s [Group]\n  C --> D\n  subgraph t [Inner]\n   E[[sub]] --o F>flag] --x G{{hex}}\n  end\n end\n",
	"sequenceDiagram\n autonumber\n actor U as User\n participant A\n U->>+A: hi\n A-->>-U: yo\n Note right of A: a note\n loop every\n  A-)U: x\n end\n alt ok\n  A-xU: y\n else no\n  U->>A: z\n end\n par p\n  A->>U: one\n and q\n  A->>U: two\n end\n",
	"erDiagram\n CUSTOMER ||--o{ ORDER : places\n ORDER ||--|{ LINE : has\n CUSTOMER {\n  string name PK\n  int age\n }\n",
	"classDiagram\n class Animal {\n  <<interface>>\n  +String name\n  +swim() void\n }\n Animal <|-- Duck : is\n Animal *-- Leg\n Animal o-- Tail\n Duck ..> Water\n Duck \"1\" --> \"many\" Egg : lays\n Animal ..|> Living\n",
	"stateDiagram-v2\n [*] --> Idle\n Idle --> Working : start\n state Working {\n  [*] --> A\n  A --> B : go\n }\n state c <<choice>>\n state f <<fork>>\n Working --> c\n c --> f\n f --> [*]\n note right of Idle : waiting\n",
]

expect kinds_with_parts.all(all_themed)

## One source of each kind of chart, with the parts that have colors of their own.
charts : List(Str)
charts = [
	"xychart\n title T\n x-axis X [a, b]\n y-axis Y 0 --> 10\n bar One [1 \"one\", 2]\n line Two [3, 4]\n bar Three [5, 6]\n line Four [7, 8]\n bar Five [1, 2]\n line Six [1, 2]\n line Seven [3, 4]\n line Eight [5, 6]\n line Nine [7, 8]\n",
	"pie showData\n title T\n \"a\" : 1\n \"b\" : 2\n",
	"gantt\n title T\n excludes weekends\n topAxis\n section S\n A : done, a, 2024-01-01, 3d\n B : active, 9d\n C : crit, 1d\n D : milestone, 0d\n E : vert, 2024-01-02, 0d\n",
	"timeline\n title T\n section S\n 1 : a : b\n 2 : c\n",
	"timeline TD\n 1 : a : b\n 2 : c\n",
]

expect charts.all(all_themed)

## A chart has only paths and texts, without an `id`, and its name has the title.
expect charts.map(
	|source|
		match Diagram.draw(source) {
			Ok(tree) => if (tree.children.all(|e| (e.tag == "path" or e.tag == "text") and !e.attrs.any(|a| a.name == "id"))) value_of(tree.attrs, "aria-label") else "other elements"
			Err(_) => "an error"
		},
) == ["XY chart: T", "Pie chart: T", "Gantt chart: T", "Timeline: T", "Timeline"]

expect
	match Diagram.draw("pie\n  acctitle : Pets & co\n accDescr {\n  All\n  pets\n }\n \"a\" : 1\n") {
		Ok(tree) => value_of(tree.attrs, "aria-label") == "Pets & co" and tree.children.first() == Ok({ tag: "desc", attrs: [], text: "All pets" })
		Err(_) => Bool.False
	}

## Sources with one fault each: the line and the column of the fault, and its message.
faulty : List((Str, U64, U64, Str))
faulty = [
	# Every kind
	("pie\n %%{init: {}}%%\n \"a\" : 1", 2, 2, "A `%%{...}%%` directive is not supported: remove it."),
	("pie\n accDescr {\n \"a\" : 1", 2, 2, "`accDescr {` has no `}`."),
	("pie\n %%${Str.repeat("x", 200000)}", 1, 1, "The diagram is longer than 200000 bytes."),
	("pie\n title a <i>b</i>\n \"a\" : 1", 2, 2, "Not supported: HTML in a label: `<i>`. Only `<br>` is read; write `#lt;` for `<`."),
	("timeline\n #hearts; : a", 2, 2, "Not supported: the character name `#hearts;`. Write its number, such as `#9829;`."),
	("timeline\n ${Str.repeat("x", 501)}", 2, 2, "A text is longer than 500 bytes."),
	# XY charts
	("xychart", 1, 1, "The chart has no data: add a `bar [...]` or a `line [...]`."),
	("xychart\n bar []", 2, 6, "The list in `[ ]` is empty."),
	("xychart\n bar [1, 2", 2, 6, "The `[` has no `]` on its line."),
	("xychart\n bar [1 2]", 2, 9, "A `,` or a `]` is missing here."),
	("xychart\n bar [1,]", 2, 9, "A number is missing before `]`."),
	("xychart\n bar [1e5]", 2, 7, "`1e5` is not a number such as `12` or `-3.5`."),
	("xychart\n bar [\"a\" 1]", 2, 7, "A number is missing before this text."),
	("xychart\n bar 1, 2", 2, 2, "The values of a series are in brackets, such as `[1, 2.5, 3]`."),
	("xychart\n line \"a [1]", 2, 7, "A `\"` has no second `\"`."),
	("xychart\n title A, b\n bar [1]", 2, 9, "Put a title with `,` in quotes."),
	("xychart\n title\n bar [1]", 2, 2, "`title` has no text."),
	("xychart\n title a\n title b\n bar [1]", 3, 2, "A second `title`: a chart has one."),
	("xychart\n x-axis\n bar [1]", 2, 2, "The axis has no title and no data."),
	("xychart\n x-axis [a, \"\"]\n bar [1]", 2, 9, "A name of the x-axis is empty."),
	("xychart\n x-axis T \"a\" [b]\n bar [1]", 2, 11, "After the title of an axis comes a range such as `0 --> 100` or names in `[ ]`."),
	("xychart\n y-axis [a, b]\n bar [1]", 2, 2, "The y-axis has numbers, not names: write a range such as `0 --> 100`."),
	("xychart\n y-axis 5 --> 5\n bar [1]", 2, 9, "The range of the axis is empty: its two numbers are equal."),
	("xychart\n y-axis 5 -->\n bar [1]", 2, 14, "A number is missing before the end of the line."),
	("xychart\n x-axis [a, b]\n bar [1, 2, 3]", 2, 2, "A series has 3 values, but the x-axis has 2 names."),
	("xychart\n x-axis 1 --> 9\n bar [1, 2, 3]\n line [1]", 2, 2, "With a range on the x-axis, all series need the same number of values."),
	("xychart\n area [1]", 2, 2, "`area` starts no statement of an XY chart: `title`, `x-axis`, `y-axis`, `bar` or `line`."),
	("xychart\n${Str.repeat(" bar [1]\n", 17)}", 1, 1, "The chart has 17 series, and at most 16 can be told apart."),
	("xychart\n bar [${Str.repeat("1,", 1000)}1]", 1, 1, "A series has 1001 values. The limit is 1000."),
	("xychart\n bar [${Str.repeat("1 \"a\",", 200)}1 \"a\"]", 1, 1, "The chart has 201 values with a label. The limit is 200."),
	# Pie charts
	("pie", 1, 1, "The pie has no slices: add a line such as `\"Dogs\" : 386`."),
	("pie\n showData\n \"a\" : 1", 2, 2, "`showData` stands in the first line: `pie showData`."),
	("pie\n \"a\" : 0", 2, 2, "The value of the slice `a` is 0: it must be more than zero."),
	("pie\n \"a\" : -4.5", 2, 2, "The value of the slice `a` is -4.5: it must be more than zero."),
	("pie\n \"a\" 1", 2, 2, "After the label of a slice comes a `:` and its value, such as `\"Dogs\" : 386`."),
	("pie\n \"a : 1", 2, 2, "The label has no closing quote on its line."),
	("pie\n \"\" : 1", 2, 2, "A slice has an empty label."),
	("pie\n \"a\" : 1\n \"a\" : 2", 3, 2, "A second slice `a`: give each slice its own label."),
	# Gantt charts
	("gantt\n title A", 1, 1, "The chart has no tasks: add a line such as `Design : 2024-01-01, 3d`."),
	("gantt\n A 2024-01-01", 2, 2, "`A 2024-01-01` is no statement of a Gantt chart. A task has a `:` and then its dates."),
	("gantt\n : 2024-01-01, 1d", 2, 2, "The task has no name."),
	("gantt\n A : done", 2, 2, "The task `A` has no end: give it a length such as `3d` or a date."),
	("gantt\n A : a, , 1d", 2, 2, "The task `A` has an empty item between two `,`."),
	("gantt\n A : a, 2024-01-01, 1d, 2d", 2, 2, "A task has at most an id, a start and an end after its tags."),
	("gantt\n A : done, active, 2024-01-01, 1d", 2, 2, "The task `A` is `done` and `active`: take one."),
	("gantt\n A : vert, milestone, 2024-01-01, 1d", 2, 2, "The task `A` is `vert` and `milestone`: take one."),
	("gantt\n A : 2024-02-30, 1d", 2, 2, "The start `2024-02-30` is no date in the format `YYYY-MM-DD`, and no `after` with ids."),
	("gantt\n A : 2024-01-01, 3dX", 2, 2, "The end `3dX` is no date in the format `YYYY-MM-DD`, no length such as `3d`, and no `until` with ids."),
	("gantt\n A : 2024-01-01, 1.5M", 2, 2, "The length `1.5M` is not whole: a month or a year has no fixed number of days."),
	("gantt\n A : 2024-01-02, 2024-01-01", 2, 2, "The task `A` ends before it starts."),
	("gantt\n A : 2024-01-02, 9999y", 2, 2, "The task `A` ends after the year 9999."),
	("gantt\n A : 2024-01-01, 1d\n B : after x, 1d", 3, 2, "No task has the id `x`."),
	("gantt\n A : 2024-01-01, 1d\n B : after, 1d", 3, 2, "The task `B` names no other task after `after` or `until`."),
	("gantt\n A : a, 2024-01-01, 1d\n B : a, 2024-01-01, 1d", 3, 2, "Two tasks have the id `a`."),
	("gantt\n click a href \"x\"\n A : 2024-01-01, 1d", 2, 2, "Not supported: `click` (a link or a call)."),
	("gantt\n todayMarker stroke:#0f0\n A : 2024-01-01, 1d", 2, 2, "Not supported: a marker for the current date, because a drawing does not depend on the time. Write `todayMarker off`, or mark a date with a `vert` task."),
	("gantt\n tickInterval 0day\n A : 2024-01-01, 1d", 2, 2, "`0day` is no interval such as `1day` or `2week`."),
	("gantt\n tickInterval 1second\n A : 2024-01-01, 1d", 2, 2, "This `tickInterval` gives the axis more than 1000 steps."),
	("gantt\n excludes weekdays\n A : 2024-01-01, 1d", 2, 2, "`weekdays` is no day: write a date in the `dateFormat`, a weekday such as `sunday`, or `weekends`."),
	("gantt\n excludes\n A : 2024-01-01, 1d", 2, 2, "`excludes` has no value."),
	("gantt\n dateFormat YYYY-ww\n A : 2024-01-01, 1d", 2, 2, "Not supported: `w` in the `dateFormat` `YYYY-ww`."),
	("gantt\n axisFormat %k\n A : 2024-01-01, 1d", 2, 2, "Not supported: `%k` in the `axisFormat` `%k`."),
	("gantt\n A : a, 2024-01-01, 1d\n${Str.repeat(" B : 1d\n", 300)}", 1, 1, "The chart has 301 tasks. The limit is 300."),
	# Timelines
	("timeline\n title A", 1, 1, "The timeline has no time periods: add a line such as `2002 : LinkedIn`."),
	("timeline\n section\n 1 : a", 2, 2, "`section` has no name."),
	("timeline\n section a: b\n 1 : a", 2, 2, "The name of a section ends at a `:`. Write `#colon;` for a `:` in it."),
	("timeline\n${Str.repeat(" 1 : a\n", 101)}", 1, 1, "The timeline has 101 time periods and 101 events. The limits are 100 and 500."),
]

## `draw` tells the one fault, and `locate` its place. The value is the first wrong row.
expect
	faulty.find_first(|(source, line, col, text)| Diagram.draw(source) != Err([text]) or Diagram.locate(source, text) != Ok({ line, col }))
		== Err(NotFound)

## All faults of a chart are told, and equal ones once.
expect Diagram.draw("pie\n a\n \"b\" : x\n a\n") == Err(["`a` is no statement of a pie chart: `title`, or a label in quotes with its value.", "`x` is not a number such as `12` or `-3.5`."])
expect Diagram.locate("pie\n a\n", "Some other text.") == Err(Unknown)

## Each name that a page can set colors something.
expect {
	found = kinds_with_parts.concat(charts).fold([], |acc, source| acc.concat(styles(source)))
	Diagram.theme_names.all(|n| found.any(|s| s.contains("var(--mermaid-${n},")))
}

## The roles of the names, in a flowchart.
expect {
	found = styles("flowchart LR\n A -->|yes| B\n")
	[
		"--mermaid:themed;fill:var(--mermaid-background,#ffffff)",
		"--mermaid:themed;fill:var(--mermaid-node,#ffffff);stroke:var(--mermaid-border,#28253d)",
		"--mermaid:themed;fill:var(--mermaid-text,#28253d)",
		"--mermaid:themed;stroke:var(--mermaid-line,#000000)",
		"--mermaid:themed;fill:var(--mermaid-line,#000000)",
		"--mermaid:themed;fill:var(--mermaid-label,#e6e6e6)",
		"--mermaid:themed;stroke:var(--mermaid-label,#666666)",
	].all(|style| found.contains(style))
}

## A color that the source sets stays as written, also when it is a default color.
expect
	match Diagram.draw("flowchart LR\n A --> B\n style A fill:#ffffff,stroke:#28253d,color:#28253d\n linkStyle 0 stroke:#000000\n") {
		Ok(svg) => {
			# The edge with its arrow head, then the box of A with its label.
			of_source = svg.children.keep_if(|e| value_of(e.attrs, "style") == "")
			of_source.map(|e| "${e.tag} ${value_of(e.attrs, "fill")} ${value_of(e.attrs, "stroke")} ${e.text}") == ["path none #000000 ", "path #000000  ", "path #ffffff #28253d ", "text #28253d  A"]
		}
		Err(_) => Bool.False
	}

## Also a color of `classDef`, and one that is a probe color.
expect {
	found = styles("flowchart LR\n A[x]\n classDef c fill:#01fe01,stroke:#000000,color:#01fe03\n class A c\n")
	found.keep_if(|s| s.contains("--mermaid-node") or s.contains("--mermaid-border") or s.contains("--mermaid-text")) == []
}

## No text of the source gets into a `style`.
expect styles("flowchart LR\n A[\"x;fill:red}\"] -->|#quot;);}| B\n accTitle: ;stroke:red\n").all(
	|s| s.split_on(";").all(|d| d == "" or d == "--mermaid:themed" or d.starts_with("fill:var(--mermaid-") or d.starts_with("stroke:var(--mermaid-")),
)
