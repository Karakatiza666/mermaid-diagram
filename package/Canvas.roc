## A drawing in progress: SVG elements in paint order, and the box that holds all of them,
## text too. The view of the picture is that box, so that nothing leaves the picture.
import mermaid.Drawing
import Letters
import Tree

Canvas :: { elements : List(Tree.Element), box : Bounds }.{

	Bounds : { left : F64, top : F64, right : F64, bottom : F64 }

	Point : { x : F64, y : F64 }

	## A color: the name of the theme color, and the color when a page does not set it.
	Ink : { name : Str, value : Str }

	Paint : { fill : [NoFill, Fill(Ink)], stroke : [NoStroke, Stroke({ ink : Ink, width : F64 })], opacity : F64 }

	Align : [Start, Center, End]

	## One line of text. `y` is its baseline. `turn` is in degrees, clockwise, about the point.
	Label : { text : Str, x : F64, y : F64, size : F64, align : Align, bold : Bool, turn : F64 }

	background : Ink
	background = { name: "background", value: "#ffffff" }
	text_ink : Ink
	text_ink = { name: "text", value: "#28253d" }
	line_ink : Ink
	line_ink = { name: "line", value: "#28253d" }
	border : Ink
	border = { name: "border", value: "#28253d" }
	node : Ink
	node = { name: "node", value: "#ffffff" }
	group : Ink
	group = { name: "group", value: "#f0f1f6" }

	## The colors of data series. Each has a contrast of 3:1 or more to white, #eef8fb and
	## #162346, and two neighbors differ with protanopia, deuteranopia and tritanopia.
	series_colors : List(Str)
	series_colors = ["#1b8eec", "#e55616", "#8c5cad", "#3f9a6f", "#e243da", "#b24f63", "#675afa", "#f24b8e"]

	series_names : List(Str)
	series_names = Canvas.series_colors.map_with_index(|_, i| "series-${(i + 1).to_str()}")

	## The color of the series `i` (from 0). The colors start again after the last one.
	series : U64 -> Ink
	series = |i| {
		n = i % Canvas.series_colors.len()
		{ name: Canvas.series_names.get(n) ?? "", value: Canvas.series_colors.get(n) ?? "" }
	}

	filled : Ink -> Paint
	filled = |ink| { fill: Fill(ink), stroke: NoStroke, opacity: 1 }

	outlined : Ink, F64 -> Paint
	outlined = |ink, width| { fill: NoFill, stroke: Stroke({ ink, width }), opacity: 1 }

	## A hairline of the grid of a chart.
	hairline : Paint
	hairline = { ..Canvas.outlined(Canvas.line_ink, 1), opacity: 0.18 }

	empty : Canvas
	empty = { elements: [], box: { left: 0, top: 0, right: 0, bottom: 0 } }

	bounds : Canvas -> Bounds
	bounds = |canvas| canvas.box

	shape : Canvas, List(Drawing.Segment), Paint -> Canvas
	shape = |canvas, path, paint| {
		half = match paint.stroke {
			Stroke({ width, .. }) => width / 2
			NoStroke => 0
		}
		around = |b, p| { left: b.left.min(p.x - half), top: b.top.min(p.y - half), right: b.right.max(p.x + half), bottom: b.bottom.max(p.y + half) }
		larger = path.fold(
			canvas.box,
			|b, segment|
				match segment {
					MoveTo(p) => around(b, p)
					LineTo(p) => around(b, p)
					CubicTo(c) => around(around(around(b, c.control_1), c.control_2), c.end)
					Close => b
				},
		)
		if path.is_empty() {
			canvas
		} else {
			{ elements: canvas.elements.append(shape_element(path, paint)), box: larger }
		}
	}

	line : Canvas, Point, Point, Paint -> Canvas
	line = |canvas, from, to, paint| Canvas.shape(canvas, [MoveTo(from), LineTo(to)], paint)

	text : Canvas, Label -> Canvas
	text = |canvas, label|
		if label.text == "" {
			canvas
		} else {
			{ elements: canvas.elements.append(text_element(label)), box: Canvas.join(canvas.box, Canvas.label_box(label)) }
		}

	## A label at the start of a line, in regular letters.
	plain : Str, F64, F64, F64 -> Label
	plain = |content, x, y, size| { text: content, x, y, size, align: Start, bold: Bool.False, turn: 0 }

	## Lines of text one below the other. `label` is the first line, without its text.
	lines : Canvas, List(Str), Label -> Canvas
	lines = |canvas, all, label|
		all.fold_with_index(canvas, |acc, line_text, i| Canvas.text(acc, { ..label, text: line_text, y: label.y + i.to_f64() * label.size * Letters.line_height }))

	join : Bounds, Bounds -> Bounds
	join = |a, b| { left: a.left.min(b.left), top: a.top.min(b.top), right: a.right.max(b.right), bottom: a.bottom.max(b.bottom) }

	overlap : Bounds, Bounds -> Bool
	overlap = |a, b| a.left < b.right and b.left < a.right and a.top < b.bottom and b.top < a.bottom

	## The box of a label.
	label_box : Label -> Bounds
	label_box = |label| {
		# A bold letter is up to a tenth wider.
		width = Letters.width(label.text, label.size) * (if (label.bold) 1.1 else 1)
		left = match label.align {
			Start => 0
			Center => -width / 2
			End => -width
		}
		angle = label.turn * F64.pi / 180
		sin = if (label.turn == 0) 0 else F64.sin(angle)
		cos = if (label.turn == 0) 1 else F64.cos(angle)
		corner = |x, y| { x: label.x + x * cos - y * sin, y: label.y + x * sin + y * cos }
		top = -Letters.ascent * label.size
		bottom = Letters.descent * label.size
		first = corner(left, top)
		[corner(left + width, top), corner(left, bottom), corner(left + width, bottom)].fold(
			{ left: first.x, top: first.y, right: first.x, bottom: first.y },
			|b, p| { left: b.left.min(p.x), top: b.top.min(p.y), right: b.right.max(p.x), bottom: b.bottom.max(p.y) },
		)
	}

	## The places of the items of a legend with these widths: in rows of at most `limit`, each row
	## `row` high, from the point (0, 0).
	flow : List(F64), F64, F64 -> List(Point)
	flow = |widths, limit, row| {
		var $places = []
		var $x = 0
		var $y = 0
		for width in widths {
			if $x > 0 and $x + width > limit {
				$x = 0
				$y = $y + row
			}
			$places = $places.append({ x: $x, y: $y })
			$x = $x + width
		}
		$places
	}

	## The drawing with a title centered above it.
	titled : Canvas, Str -> Canvas
	titled = |canvas, title| {
		size = 18
		all = Letters.wrap(title, size, (canvas.box.right - canvas.box.left).max(360))
		if title == "" {
			canvas
		} else {
			y = canvas.box.top - 18 - (all.len() - 1).to_f64() * size * Letters.line_height
			Canvas.lines(canvas, all, { text: "", x: (canvas.box.left + canvas.box.right) / 2, y, size, align: Center, bold: Bool.False, turn: 0 })
		}
	}

	## The `svg` element: the drawing on a background, with a margin.
	finish : Canvas, Str, Str -> Tree.Svg
	finish = |canvas, name, descr| {
		margin = 16
		around = {
			x: canvas.box.left - margin,
			y: canvas.box.top - margin,
			width: canvas.box.right - canvas.box.left + 2 * margin,
			height: canvas.box.bottom - canvas.box.top + 2 * margin,
		}
		Tree.svg(around, name, descr, [shape_element(Drawing.rectangle(around), Canvas.filled(Canvas.background))].concat(canvas.elements))
	}
}

shape_element : List(Drawing.Segment), Canvas.Paint -> Tree.Element
shape_element = |path, paint| {
	(fill, fill_declaration) = match paint.fill {
		Fill(ink) => (ink.value, Tree.themed("fill", ink.name, ink.value))
		NoFill => ("none", "")
	}
	(stroke, stroke_declaration) = match paint.stroke {
		Stroke({ ink, width }) => ([Tree.attr("stroke", ink.value), Tree.attr("stroke-width", Tree.number(width))], Tree.themed("stroke", ink.name, ink.value))
		NoStroke => ([], "")
	}
	opacity = if (paint.opacity < 1) [Tree.attr("opacity", Tree.number(paint.opacity))] else []
	attrs = [Tree.attr("d", Tree.path_data(path)), Tree.attr("fill", fill)].concat(stroke).concat(opacity)
	{ tag: "path", attrs: attrs.concat(Tree.theme_style([fill_declaration, stroke_declaration])), text: "" }
}

text_element : Canvas.Label -> Tree.Element
text_element = |label| {
	x = Tree.number(label.x)
	y = Tree.number(label.y)
	anchor = match label.align {
		Start => []
		Center => [Tree.attr("text-anchor", "middle")]
		End => [Tree.attr("text-anchor", "end")]
	}
	bold = if (label.bold) [Tree.attr("font-weight", "bold")] else []
	turn = if (label.turn == 0) [] else [Tree.attr("transform", "rotate(${Tree.number(label.turn)} ${x} ${y})")]
	ink = Canvas.text_ink
	{
		tag: "text",
		attrs: [Tree.attr("x", x), Tree.attr("y", y), Tree.typeface, Tree.attr("font-size", Tree.number(label.size)), Tree.attr("fill", ink.value)]
			.concat(anchor)
			.concat(bold)
			.concat(turn)
			.concat(Tree.theme_style([Tree.themed("fill", ink.name, ink.value)])),
		text: label.text,
	}
}

expect Canvas.flow([50, 50, 50, 200], 120, 10) == [{ x: 0, y: 0 }, { x: 50, y: 0 }, { x: 0, y: 10 }, { x: 0, y: 20 }]

## A label turned by a quarter goes up from its point, and the view holds it.
expect {
	b = Canvas.label_box({ ..Canvas.plain("AA", 5, 0, 10), turn: -90 })
	(b.top + 13.8).abs() < 0.001 and b.bottom.abs() < 0.001 and (b.left - 5 + 9.7).abs() < 0.001
}
