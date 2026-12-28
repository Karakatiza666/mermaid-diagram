## The SVG elements of a diagram, as data, and how numbers, colors and text are written in
## them.
import mermaid.Drawing

Tree :: [].{

	Attr : { name : Str, value : Str }

	Element : { tag : Str, attrs : List(Attr), text : Str }

	Svg : { attrs : List(Attr), children : List(Element) }

	attr : Str, Str -> Attr
	attr = |name, value| { name, value }

	## The `svg` element with the view `box`, the name and the description (`""`: none).
	svg : { x : F64, y : F64, width : F64, height : F64 }, Str, Str, List(Element) -> Svg
	svg = |box, name, descr, children| {
		width = Tree.number(box.width.max(0))
		height = Tree.number(box.height.max(0))
		desc = if (descr == "") [] else [{ tag: "desc", attrs: [], text: descr }]
		{
			attrs: [
				Tree.attr("viewBox", "${Tree.number(box.x)} ${Tree.number(box.y)} ${width} ${height}"),
				Tree.attr("width", width),
				Tree.attr("height", height),
				Tree.attr("role", "img"),
				Tree.attr("aria-label", name),
				# A wide diagram shrinks to the width of its place.
				Tree.attr("style", "max-width: 100%; height: auto"),
			],
			children: desc.concat(children),
		}
	}

	## The SVG text of the tree, a document of its own.
	document : Svg -> Str
	document = |tree| {
		attrs = |list| Str.join_with(list.map(|a| " ${a.name}=\"${escape(a.value)}\""), "")
		children = tree.children.map(
			|e| if (e.text == "") "<${e.tag}${attrs(e.attrs)}/>\n" else "<${e.tag}${attrs(e.attrs)}>${escape(e.text)}</${e.tag}>\n",
		)
		"<svg xmlns=\"http://www.w3.org/2000/svg\"${attrs(tree.attrs)}>\n${Str.join_with(children, "")}</svg>\n"
	}

	## The CSS declaration that takes the color of `property` from `--mermaid-<name>`, and
	## `default` when a page does not set it.
	themed : Str, Str, Str -> Str
	themed = |property, name, default| "${property}:var(--mermaid-${name},${default})"

	## The `style` attribute of the declarations, or none. It starts with a custom property: usvg
	## (Blitz), which does not know `var()`, then drops the whole attribute and keeps `fill` and
	## `stroke`.
	theme_style : List(Str) -> List(Attr)
	theme_style = |declarations| {
		set = declarations.keep_if(|d| d != "")
		if (set.is_empty()) [] else [Tree.attr("style", Str.join_with(["--mermaid:themed"].concat(set), ";"))]
	}

	## The typeface the labels are measured with; it is not embedded.
	typeface : Attr
	typeface = { name: "font-family", value: "Inter, sans-serif" }

	## The `d` attribute of a path.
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

	## A number with at most three decimals, no exponent and no `-0`; `0` for one that is not
	## finite or too large.
	number : F64 -> Str
	number = |value| {
		scaled = if (F64.is_finite(value) and value.abs() < 9.0e12) (value * 1000).round_to_i64_try() ?? 0 else 0
		magnitude = scaled.abs()
		sign = if (scaled < 0) "-" else ""
		whole = (magnitude // 1000).to_str()
		digits = (1000 + magnitude % 1000).to_str().to_utf8().drop_first(1)
		var $len = digits.len()
		while $len > 0 and (digits.get($len - 1) ?? '0') == '0' {
			$len = $len - 1
		}
		if ($len == 0) "${sign}${whole}" else "${sign}${whole}.${Str.from_utf8_lossy(digits.take_first($len))}"
	}

	## Text without the control characters, which neither HTML nor Roc source holds.
	clean : Str -> Str
	clean = |s| Str.from_utf8_lossy(s.to_utf8().keep_if(|b| b >= 0x20 and b != 0x7F))
}

escape : Str -> Str
escape = |s| s.replace_each("&", "&amp;").replace_each("<", "&lt;").replace_each(">", "&gt;").replace_each("\"", "&quot;")

expect Tree.number(-0.0001) == "0"
expect Tree.number(-3.5) == "-3.5"
expect Tree.number(1.0005) == "1.001"
expect Tree.number(12) == "12"
expect Tree.document({ attrs: [Tree.attr("a", "\"<")], children: [{ tag: "text", attrs: [], text: "x & <y>" }] })
	== "<svg xmlns=\"http://www.w3.org/2000/svg\" a=\"&quot;&lt;\">\n<text>x &amp; &lt;y&gt;</text>\n</svg>\n"
