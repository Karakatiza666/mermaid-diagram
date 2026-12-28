## The kinds of diagram that the `mermaid` package of lukewilliamboswell/roc-graph-layout
## draws, as an SVG element tree: flowchart, sequence, entity relationship, class and state
## diagrams.
import mermaid.Drawing
import mermaid.Mermaid
import mermaid.Theme
import Source
import Tree

Graph :: [].{

	## The names of the theme colors, in the order of `probe_theme`.
	theme_names : List(Str)
	theme_names = ["background", "node", "border", "text", "line", "label", "group", "note"]

	## The diagram of `source`, or what is wrong with it (one message or more).
	##
	## `accTitle:` sets the name of the diagram (`aria-label`; else its kind) and `accDescr:`
	## or `accDescr { ... }` its description (a `desc` element).
	draw : Str -> Try(Tree.Svg, List(Str))
	draw = |source|
		match read(source) {
			Ok({ picture, meta }) => {
				# A second drawing in other colors tells which colors are the theme's.
				probe_items =
					match Mermaid.draw_with(meta.source, Mermaid.Options.{ theme: probe_theme }) {
						Ok(probed) if probed.items.len() == picture.items.len() => probed.items
						_ => picture.items
					}
				Ok(tree(picture, probe_items, if (meta.name == "") kind(meta.source) else meta.name, meta.descr))
			}
			Err(messages) => Err(messages)
		}

	## The line and the column (1-based, in bytes) of `text`, a message of `draw(source)`, or
	## `Err(Unknown)` when no line is known to be its cause. For a fault of the syntax it is a
	## line without which the diagram draws. It draws the source once for each line that it
	## tries, so it is for build tools, not for text from strangers.
	locate : Str, Str -> Try({ line : U64, col : U64 }, [Unknown])
	locate = |source, text| {
		meta = Source.access(source)
		written = source.split_on("\n")
		if meta.bad_line != 0 {
			if (text == meta.bad) Ok(Source.at(written, meta.bad_line)) else Err(Unknown)
		} else if text == no_diagram {
			Ok({ line: 1, col: 1 })
		} else if text == directive or text == no_kind or text.starts_with("Not supported: diagram type:") {
			match Source.header(meta.source) {
				Ok(n) => Ok(Source.at(written, n))
				Err(_) => Err(Unknown)
			}
		} else {
			lines = meta.source.split_on("\n")
			messages =
				match read(source) {
					Err(found) => found
					Ok(_) => []
				}
			# The lines that hold the text the message names are tried first.
			near = (text.split_on("`").get(1) ?? "").trim()
			numbers = lines.fold_with_index([], |acc, line, i| if (line.trim() == "") acc else acc.append(i + 1))
			named = |n| near != "" and (lines.get(n - 1) ?? "").contains(near)
			order = numbers.keep_if(named).concat(numbers.drop_if(named))
			if lines.len() > 300 {
				return Err(Unknown)
			}
			for n in order {
				rest = Str.join_with(lines.map_with_index(|line, i| if (i + 1 == n) "" else line), "\n")
				fixed =
					match read(rest) {
						Ok(_) => Bool.True
						Err(found) => !found.contains(text) and found.all(|m| messages.contains(m))
					}
				if fixed {
					return Ok(Source.at(written, n))
				}
			}
			Err(Unknown)
		}
	}
}

## The drawing of `source` in the default colors, with its `accTitle` and `accDescr`, or what
## is wrong with `source`.
read : Str -> Try({ picture : Drawing.Picture, meta : Source.Access }, List(Str))
read = |source| {
	meta = Source.access(source)
	if meta.bad_line != 0 {
		Err([meta.bad])
	} else if Source.header(meta.source) == Err(None) {
		Err([no_diagram])
	} else {
		match Mermaid.draw(meta.source) {
			Ok(picture) => Ok({ picture, meta })
			Err(problems) => Err(problems.map(|p| explain(message(p), meta.source)))
		}
	}
}

no_diagram : Str
no_diagram = "The block has no diagram."

directive : Str
directive = "A `%%{...}%%` directive is not supported: remove it."

no_kind : Str
no_kind = "The block does not start with a kind of diagram, such as `flowchart`."

## A clearer message for a first line in which the `mermaid` package finds no kind.
explain : Str, Str -> Str
explain = |text, source|
	if text != "Not supported: diagram type: ." {
		text
	} else {
		lines = source.split_on("\n")
		first = match Source.header(source) {
			Ok(n) => (lines.get(n - 1) ?? "").trim()
			Err(_) => ""
		}
		if (first.starts_with("%%{")) directive else no_kind
	}

message : Mermaid.Problem -> Str
message = |problem|
	match problem {
		Syntax({ near }) => if (near.trim() == "") "This line is not complete or not valid in this diagram." else "The text near `${near.trim()}` is not valid in this diagram."
		Unsupported(what) => "Not supported: ${what}."
		NotAFlowchart => "This is not a flowchart."
		TooManyEdges => "The diagram has too many edges."
		MissingLinkStyleEdge(edge) => "`linkStyle` names an edge that the diagram does not have: ${edge}."
		UnnamedGroup => "A subgraph has no name."
		InvalidTheme(field) => "The theme value `${field}` is not valid."
	}

## The name of a diagram with no `accTitle`, from its first line.
kind : Str -> Str
kind = |source| {
	first = source.split_on("\n").map(|l| l.trim()).keep_if(|l| l != "" and !l.starts_with("%%")).first() ?? ""
	if first.starts_with("sequenceDiagram") {
		"Sequence diagram"
	} else if first.starts_with("erDiagram") {
		"Entity relationship diagram"
	} else if first.starts_with("classDiagram") {
		"Class diagram"
	} else if first.starts_with("stateDiagram") {
		"State diagram"
	} else {
		"Flowchart"
	}
}

## A color of `probe_theme`, one that no theme color of a diagram is: `blue` tells them apart.
probe_color : U8 -> Drawing.Color
probe_color = |blue| { red: 1, green: 254, blue }

## The theme with each color replaced by the probe color of its name: `probe_color(i)` for
## `theme_names[i]`. The two opacities make the colors that the package blends come out as the
## color of one name: a label background as `label`, a shadow as `background`.
probe_theme : Theme.Options
probe_theme = {
	background = probe_color(0)
	node = probe_color(1)
	border = probe_color(2)
	text = probe_color(3)
	line = probe_color(4)
	label = probe_color(5)
	group = probe_color(6)
	note = probe_color(7)
	Theme.Options.{
		background,
		node_fill: node,
		node_stroke: border,
		node_text: text,
		node_palette: [{ fill: node, stroke: border }],
		note_fill: note,
		note_stroke: border,
		note_text: text,
		line,
		label_background: label,
		label_background_opacity: 0.999,
		transition_label_background: label,
		message_colors: Theme.MessageColors.{ line, note_stroke: border, control_fill: label },
		label_text: text,
		accent: text,
		group_fill: group,
		group_stroke: border,
		shadow: Shadow({ dx: 4, dy: 4, opacity: 0.0001 }),
	}
}

## The CSS declaration of `property` for a color drawn as `default`, and as `probed` in the
## drawing with `probe_theme`. It is `""` for a color that does not come from the theme. A
## color that the source sets is equal in both drawings, also when it is a probe color.
declaration : Str, Drawing.Color, Drawing.Color -> Str
declaration = |property, default, probed|
	if default == probed or probed.red != 1 or probed.green != 254 {
		""
	} else {
		match Graph.theme_names.get(probed.blue.to_u64()) {
			Ok(name) => Tree.themed(property, name, color(default))
			Err(_) => ""
		}
	}

tree : Drawing.Picture, List(Drawing.Item), Str, Str -> Tree.Svg
tree = |picture, probe_items, name, descr|
	Tree.svg(picture.view, name, descr, picture.items.fold_with_index([], |out, item, i| add(out, item, probe_items.get(i) ?? item)))

## `out` with the element of `item`. `probed` is the same item of the drawing with `probe_theme`.
add : List(Tree.Element), Drawing.Item, Drawing.Item -> List(Tree.Element)
add = |out, item, probed|
	match item {
		Shape(shape) => {
			other =
				match probed {
					Shape(s) => s.paint
					_ => shape.paint
				}
			(fill, fill_declaration) =
				match (shape.paint.fill, other.fill) {
					(Fill(c), Fill(p)) => (color(c), declaration("fill", c, p))
					(Fill(c), NoFill) => (color(c), "")
					(NoFill, _) => ("none", "")
				}
			(stroke, stroke_declaration) =
				match (shape.paint.stroke, other.stroke) {
					(Stroke(s), Stroke(p)) => ([Tree.attr("stroke", color(s.color)), Tree.attr("stroke-width", Tree.number(s.width))], declaration("stroke", s.color, p.color))
					(Stroke(s), NoStroke) => ([Tree.attr("stroke", color(s.color)), Tree.attr("stroke-width", Tree.number(s.width))], "")
					(NoStroke, _) => ([], "")
				}
			d = path_data(shape.path)
			if d == "" or (fill == "none" and stroke.is_empty()) {
				out
			} else {
				attrs = [Tree.attr("d", d), Tree.attr("fill", fill)].concat(stroke).concat(Tree.theme_style([fill_declaration, stroke_declaration]))
				out.append({ tag: "path", attrs, text: "" })
			}
		}
		Text(label) => out.append(text_element(label, label_of(probed, label), []))
		StyledText(styled) => {
			italic = if (styled.italic) [Tree.attr("font-style", "italic")] else []
			underline = if (styled.underline) [Tree.attr("text-decoration", "underline")] else []
			bold = if (styled.bold) [Tree.attr("font-weight", "bold")] else []
			out.append(text_element(styled.label, label_of(probed, styled.label), italic.concat(underline).concat(bold)))
		}
	}

label_of : Drawing.Item, Drawing.Label -> Drawing.Label
label_of = |item, fallback|
	match item {
		Text(label) => label
		StyledText(styled) => styled.label
		Shape(_) => fallback
	}

text_element : Drawing.Label, Drawing.Label, List(Tree.Attr) -> Tree.Element
text_element = |label, probed, more| {
	anchor = match label.align {
		Start => []
		Center => [Tree.attr("text-anchor", "middle")]
		End => [Tree.attr("text-anchor", "end")]
	}
	{
		tag: "text",
		attrs: [
			Tree.attr("x", Tree.number(label.origin.x)),
			Tree.attr("y", Tree.number(label.origin.y)),
			# The typeface the labels are measured with; it is not embedded.
			Tree.attr("font-family", "Inter, sans-serif"),
			Tree.attr("font-size", Tree.number(label.size)),
			Tree.attr("fill", color(label.color)),
		].concat(anchor).concat(more).concat(Tree.theme_style([declaration("fill", label.color, probed.color)])),
		text: Tree.clean(label.text),
	}
}

path_data : List(Drawing.Segment) -> Str
path_data = |path| {
	pt = |p| "${Tree.number(p.x)} ${Tree.number(p.y)}"
	Str.join_with(
		path.map(
			|segment|
				match segment {
					MoveTo(p) => "M${pt(p)}"
					LineTo(p) => "L${pt(p)}"
					CubicTo(c) => "C${pt(c.control_1)} ${pt(c.control_2)} ${pt(c.end)}"
					Close => "Z"
				},
		),
		"",
	)
}

## `#rrggbb`.
color : Drawing.Color -> Str
color = |c| {
	digit = |d| if (d < 10) '0' + d else 'a' + d - 10
	Str.from_utf8_lossy([c.red, c.green, c.blue].fold(['#'], |acc, b| acc.append(digit(b // 16)).append(digit(b % 16))))
}
