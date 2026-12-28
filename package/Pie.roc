## Pie charts (`pie`): the reader and the drawing.
import mermaid.Drawing
import Canvas
import Letters
import Scale
import Source

Pie :: [].{

	## `written` is the value as the source has it.
	Slice : { label : Str, value : F64, written : Str }

	Chart : { title : Str, has_values : Bool, slices : List(Slice) }

	max_slices : U64
	max_slices = 50

	parse : Str -> Try(Chart, List(Source.Fault))
	parse = |source| {
		all = Source.lines(source)
		first = all.first() ?? { line: 1, col: 1, text: "" }
		after_pie = first.text.drop_prefix("pie").trim()
		(has_values, after_header) = match after_word(after_pie, "showData") {
			Ok(rest) => (Bool.True, rest)
			Err(_) => (Bool.False, after_pie)
		}
		var $title = Err(None)
		var $slices = []
		var $faults = []
		for line in [{ ..first, text: after_header }].concat(all.drop_first(1)) {
			if line.text == "" {
				{}
			} else {
				match statement(line.text) {
					Ok(Title(text)) => {
						if $title.is_ok() {
							$faults = $faults.append(Source.fault(line, "A second `title`: a chart has one."))
						}
						$title = Ok(text)
					}
					Ok(Slice(slice)) => {
						if $slices.any(|s| s.label == slice.label) {
							$faults = $faults.append(Source.fault(line, "A second slice `${slice.label}`: give each slice its own label."))
						}
						$slices = $slices.append(slice)
					}
					Err(text) => {
						$faults = $faults.append(Source.fault(line, text))
					}
				}
			}
		}
		if !$faults.is_empty() {
			Err($faults)
		} else if $slices.is_empty() {
			Err([Source.fault(first, "The pie has no slices: add a line such as `\"Dogs\" : 386`.")])
		} else if $slices.len() > Pie.max_slices {
			Err([Source.fault(first, "The pie has ${$slices.len().to_str()} slices. The limit is ${Pie.max_slices.to_str()}.")])
		} else {
			Ok({ title: $title ?? "", has_values, slices: $slices })
		}
	}

	draw : Chart -> Canvas
	draw = |chart| Canvas.titled(legend(percents(slices(Canvas.empty, chart), chart), chart), chart.title)
}

## The text after `word` at the start, when a blank or nothing follows it.
after_word : Str, Str -> Try(Str, [None])
after_word = |text, word|
	if text == word or text.starts_with("${word} ") or text.starts_with("${word}\t") {
		Ok(text.drop_prefix(word).trim())
	} else {
		Err(None)
	}

statement : Str -> Try([Title(Str), Slice(Pie.Slice)], Str)
statement = |text| {
	match after_word(text, "title") {
		Ok(title) => return if (title == "") Err("`title` has no text.") else Ok(Title(Letters.read(title)?))
		Err(_) => {}
	}
	if after_word(text, "showData").is_ok() {
		return Err("`showData` stands in the first line: `pie showData`.")
	}
	{ inside, after } = quoted(text)?
	label = Letters.read(inside)?
	value_text = after.trim()
	if label == "" {
		Err("A slice has an empty label.")
	} else if !value_text.starts_with(":") {
		Err("After the label of a slice comes a `:` and its value, such as `\"Dogs\" : 386`.")
	} else {
		written = value_text.drop_prefix(":").trim()
		value = Scale.read(written)?
		if value <= 0 {
			Err("The value of the slice `${label}` is ${written}: it must be more than zero.")
		} else {
			Ok(Slice({ label, value, written: written.drop_prefix("+") }))
		}
	}
}

## The text in the quotes at the start of `text`, and what follows. A `\` takes the next
## character as it is, and `\n` is a line break.
quoted : Str -> Try({ inside : Str, after : Str }, Str)
quoted = |text| {
	bytes = text.to_utf8()
	quote = bytes.first() ?? 0
	if quote != '"' and quote != '\'' {
		return Err("`${text}` is no statement of a pie chart: `title`, or a label in quotes with its value.")
	}
	var $inside = []
	var $at = 1
	while $at < bytes.len() {
		byte = bytes.get($at) ?? 0
		if byte == quote {
			return Ok({ inside: Str.from_utf8_lossy($inside), after: Str.from_utf8_lossy(bytes.drop_first($at + 1)) })
		} else if byte == '\\' {
			next = bytes.get($at + 1) ?? ' '
			$inside = if (next == 'n') $inside.concat(['<', 'b', 'r', '>']) else $inside.append(next)
			$at = $at + 2
		} else {
			$inside = $inside.append(byte)
			$at = $at + 1
		}
	}
	Err("The label has no closing quote on its line.")
}

radius : F64
radius = 130

text_size : F64
text_size = 13

## Each slice with the angles of its two sides, clockwise from the top, in radians.
Wedge : { i : U64, from : F64, to : F64, share : F64 }

wedges : Pie.Chart -> List(Wedge)
wedges = |chart| {
	total = chart.slices.fold(0, |acc, s| acc + s.value)
	chart.slices.fold_with_index(
		{ sum: 0, out: [] },
		|acc, slice, i| {
			sum = acc.sum + slice.value
			{ sum, out: acc.out.append({ i, from: acc.sum / total * F64.tau, to: sum / total * F64.tau, share: slice.value / total }) }
		},
	).out
}

## The point at `angle`, `r` from the center.
polar : F64, F64 -> Canvas.Point
polar = |angle, r| { x: r * F64.sin(angle), y: -r * F64.cos(angle) }

## The color of slice `i`. When the last slice would have the color of the first one, its
## neighbor, it takes another one.
slice_ink : U64, U64 -> Canvas.Ink
slice_ink = |i, count| if (i > 0 and i + 1 == count and i % Canvas.series_colors.len() == 0) Canvas.series(3) else Canvas.series(i)

slices : Canvas, Pie.Chart -> Canvas
slices = |canvas, chart|
	wedges(chart).fold(
		canvas,
		|acc, w| {
			turn = w.to - w.from
			path =
				if w.share >= 1 {
					Drawing.ellipse({ x: 0, y: 0 }, radius, radius)
				} else {
					[MoveTo({ x: 0, y: 0 }), LineTo(polar(w.from, radius))].concat(arc(w.from, w.to)).append(Close)
				}
			# The gap between slices must not cover a thin slice.
			gap = (2.F64).min(turn * radius / 4)
			ink = slice_ink(w.i, chart.slices.len())
			stroke = if (w.share >= 1) NoStroke else Stroke({ ink: Canvas.background, width: gap })
			Canvas.shape(acc, path, { fill: Fill(ink), stroke, opacity: 1 })
		},
	)

## The arc of the rim, in pieces of at most a quarter of the circle.
arc : F64, F64 -> List(Drawing.Segment)
arc = |from, to| {
	count = (((to - from) / (F64.tau / 4)).ceiling_to_u64_try() ?? 1).max(1)
	step = (to - from) / count.to_f64()
	reach = radius * 4 / 3 * F64.tan(step / 4)
	var $path = []
	for k in 0.U64..<count {
		a = from + k.to_f64() * step
		b = a + step
		(p, q) = (polar(a, radius), polar(b, radius))
		$path = $path.append(
			CubicTo({
				control_1: { x: p.x + reach * F64.cos(a), y: p.y + reach * F64.sin(a) },
				control_2: { x: q.x - reach * F64.cos(b), y: q.y - reach * F64.sin(b) },
				end: q,
			}),
		)
	}
	$path
}

percent : F64 -> Str
percent = |share| {
	tenths = (share * 1000).round_to_u64_try() ?? 0
	if tenths == 0 {
		"<0.1%"
	} else if tenths == 1000 and share < 1 {
		">99.9%"
	} else {
		"${(tenths // 10).to_str()}.${(tenths % 10).to_str()}%"
	}
}

## The share of each slice beside it, the largest first. A text that would cover another one
## is left out: the legend has all shares.
percents : Canvas, Pie.Chart -> Canvas
percents = |canvas, chart|
	wedges(chart).sort_with(|a, b| if (a.share > b.share) Before else if (a.share < b.share) After else if (a.i < b.i) Before else After).fold(
		{ canvas, taken: [] },
		|acc, w| {
			text = percent(w.share)
			angle = (w.from + w.to) / 2
			width = Letters.width(text, text_size)
			height = text_size * (Letters.ascent + Letters.descent)
			out = polar(angle, 1)
			center = polar(angle, radius + 6 + out.x.abs() * width / 2 + out.y.abs() * height / 2)
			label = { ..Canvas.plain(text, center.x, center.y + 0.36 * text_size, text_size), align: Center }
			box = Canvas.label_box(label)
			if (acc.taken.any(|t| Canvas.overlap(t, box))) acc else { canvas: Canvas.text(acc.canvas, label), taken: acc.taken.append(box) }
		},
	).canvas

## A row for each slice, right of the pie: its color, its label with the value when the source
## has `showData`, and its share.
legend : Canvas, Pie.Chart -> Canvas
legend = |canvas, chart| {
	row_line = text_size * Letters.line_height
	names = chart.slices.map(|s| Letters.wrap(if (chart.has_values) "${s.label} [${s.written}]" else s.label, text_size, 260))
	heights = names.map(|l| l.len().to_f64() * row_line + 7)
	left = Canvas.bounds(canvas).right + 28
	right = left + 20 + names.fold(0, |acc, l| acc.max(Letters.widest(l, text_size))) + 20
	shares = wedges(chart).map(|w| percent(w.share))
	names.fold_with_index(
		{ canvas, y: -heights.fold(0, |acc, h| acc + h) / 2 },
		|acc, lines, i| {
			baseline = acc.y + 0.36 * text_size + row_line / 2
			swatch = Drawing.rounded_rectangle({ x: left, y: acc.y + row_line / 2 - 6, width: 12, height: 12 }, 2)
			with_swatch = Canvas.shape(acc.canvas, swatch, Canvas.filled(slice_ink(i, chart.slices.len())))
			with_name = Canvas.lines(with_swatch, lines, Canvas.plain("", left + 20, baseline, text_size))
			share = { ..Canvas.plain(shares.get(i) ?? "", right + Letters.widest(shares, text_size), baseline, text_size), align: End }
			{ canvas: Canvas.text(with_name, share), y: acc.y + (heights.get(i) ?? 0) }
		},
	).canvas
}

read : Str -> [Chart(Pie.Chart), Faults(List(U64), List(Str))]
read = |source|
	match Pie.parse(source) {
		Ok(chart) => Chart(chart)
		Err(faults) => Faults(faults.map(|f| f.line), faults.map(|f| f.text))
	}

expect read("pie title Pets  adopted\n \"Dogs\" : 386\n 'Ca\\'ts':85.5 %% c\n")
	== Chart({ title: "Pets adopted", has_values: Bool.False, slices: [{ label: "Dogs", value: 386, written: "386" }, { label: "Ca'ts", value: 85.5, written: "85.5" }] })
expect read("pie showData\n title A\n \"a: b\" : 1") == Chart({ title: "A", has_values: Bool.True, slices: [{ label: "a: b", value: 1, written: "1" }] })
expect read("pie\n \"a\" : 1\n \"a\" : 2\n b : 3\n") == Faults([3, 4], ["A second slice `a`: give each slice its own label.", "`b : 3` is no statement of a pie chart: `title`, or a label in quotes with its value."])
expect [1, 0.5, 0.33333, 0.00001, 0.99999].map(percent) == ["100.0%", "50.0%", "33.3%", "<0.1%", ">99.9%"]

## The slices go once around, and no slice has the color of its neighbor.
expect {
	chart = |n| { title: "", has_values: Bool.False, slices: List.repeat({ label: "a", value: 0.1, written: "0.1" }, n) }
	[1, 2, 7, 8, 9, 17, 50].all(
		|n| {
			inks = chart(n).slices.map_with_index(|_, i| slice_ink(i, n).name)
			last = wedges(chart(n)).last() ?? { i: 0, from: 0, to: 0, share: 0 }
			(last.to - F64.tau).abs() < 1.0e-9 and (n == 1 or inks.first() != inks.last()) and List.map2(inks, inks.drop_first(1), |a, b| a != b).all(|differs| differs)
		},
	)
}
