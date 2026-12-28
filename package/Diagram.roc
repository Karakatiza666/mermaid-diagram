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
	## `accTitle:` sets the name of the diagram (`aria-label`; else its kind) and `accDescr:`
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

## Each name that a page can set colors something.
expect {
	found = kinds_with_parts.fold([], |acc, source| acc.concat(styles(source)))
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
