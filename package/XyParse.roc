## The source of an XY chart (`xychart`, `xychart-beta`), read into a `Chart`.
##
## The syntax is that of Mermaid 13. A little more is read: characters such as `(` or `%` in a
## text without quotes, and a title that has the words `bar` or `line`.
import Letters
import Scale
import Source

XyParse :: [].{

	Point : { value : F64, label : Str }

	Plot : { kind : [Bar, Line], name : Str, points : List(Point) }

	## `Auto`: the x axis counts the points, and the y axis holds the values. `low` and `high`
	## are in the order of the source, so an axis can run down.
	Ends : { low : F64, high : F64 }

	Chart : {
		horizontal : Bool,
		title : Str,
		x_title : Str,
		x : [Auto, Names(List(Str)), Span(Ends)],
		y_title : Str,
		y : [Auto, Span(Ends)],
		plots : List(Plot),
	}

	max_plots : U64
	max_plots = 16

	max_points : U64
	max_points = 1000

	## Each label searches a free place among all others, so many labels take a long time.
	max_labels : U64
	max_labels = 200

	parse : Str -> Try(Chart, List(Source.Fault))
	parse = |source| {
		all = tokens(source)
		var $chart = { horizontal: Bool.False, title: "", x_title: "", x: Auto, y_title: "", y: Auto, plots: [] }
		var $seen = []
		var $faults = []
		(start, horizontal) = header(all)
		$chart = { ..$chart, horizontal }
		var $at = start
		while $at < all.len() {
			first = token(all, $at)
			if first.what == Break {
				$at = $at + 1
			} else {
				match statement(all, $at) {
					Ok({ part, next }) => {
						(name, changed) = match part {
							Title(text) => ("title", { ..$chart, title: text })
							XAxis({ title, data }) => ("x-axis", { ..$chart, x_title: title, x: data })
							YAxis({ title, data }) => ("y-axis", { ..$chart, y_title: title, y: data })
							Plot(series) => ("", { ..$chart, plots: $chart.plots.append(series) })
						}
						if name != "" and $seen.contains(name) {
							$faults = $faults.append({ line: first.line, col: first.col, text: "A second `${name}`: a chart has one." })
						}
						$seen = $seen.append(name)
						$chart = changed
						$at = next
					}
					Err({ token: bad, text }) => {
						$faults = $faults.append({ line: bad.line, col: bad.col, text })
						$at = end_of_line(all, $at)
					}
				}
			}
		}
		if $faults.is_empty() {
			chart = $chart
			whole_chart_fault(chart, all).map_ok(|_| chart).map_err(|f| [f])
		} else {
			Err($faults)
		}
	}
}

## What only the whole chart shows.
whole_chart_fault : XyParse.Chart, List(Token) -> Try({}, Source.Fault)
whole_chart_fault = |chart, all| {
	starts = |word| all.find_first(|t| is_word(t, word)) ?? token(all, 0)
	at = |t, text| Err({ line: t.line, col: t.col, text })
	most = chart.plots.fold(0, |acc, p| acc.max(p.points.len()))
	labeled = chart.plots.fold(0, |acc, p| acc + p.points.count_if(|point| point.label != ""))
	if chart.plots.is_empty() {
		at(token(all, 0), "The chart has no data: add a `bar [...]` or a `line [...]`.")
	} else if chart.plots.len() > XyParse.max_plots {
		at(token(all, 0), "The chart has ${chart.plots.len().to_str()} series, and at most ${XyParse.max_plots.to_str()} can be told apart.")
	} else if most > XyParse.max_points {
		at(token(all, 0), "A series has ${most.to_str()} values. The limit is ${XyParse.max_points.to_str()}.")
	} else if labeled > XyParse.max_labels {
		at(token(all, 0), "The chart has ${labeled.to_str()} values with a label. The limit is ${XyParse.max_labels.to_str()}.")
	} else {
		match chart.x {
			Names(names) if most > names.len() => at(starts("x-axis"), "A series has ${most.to_str()} values, but the x-axis has ${names.len().to_str()} names.")
			Span(_) if chart.plots.any(|p| p.points.len() != most) => at(starts("x-axis"), "With a range on the x-axis, all series need the same number of values.")
			_ => Ok({})
		}
	}
}

Token : { what : [Word(Str), Quoted(Str), Open, Close, Comma, Arrow, Break, Unclosed], line : U64, col : U64 }

Fault : { token : Token, text : Str }

token : List(Token), U64 -> Token
token = |all, at| all.get(at) ?? { what: Break, line: 1, col: 1 }

is_word : Token, Str -> Bool
is_word = |t, word|
	match t.what {
		Word(found) => found.caseless_ascii_equals(word)
		_ => Bool.False
	}

## The words, strings and signs of the source. A `;` ends a line, but not in `#name;`.
tokens : Str -> List(Token)
tokens = |source| {
	bytes = source.to_utf8()
	var $out = []
	var $at = 0
	var $line = 1
	var $line_start = 0
	while $at < bytes.len() {
		(line, col) = ($line, $at - $line_start + 1)
		here = |what| { what, line, col }
		byte = bytes.get($at) ?? 0
		if byte == '\n' {
			$out = $out.append(here(Break))
			$at = $at + 1
			$line = $line + 1
			$line_start = $at
		} else if byte <= ' ' {
			$at = $at + 1
		} else if byte == '"' {
			rest = bytes.drop_first($at + 1)
			match rest.find_first_index(|b| b == '"') {
				Ok(len) => {
					inside = rest.take_first(len)
					$out = $out.append(here(Quoted(Str.from_utf8_lossy(inside.map(|b| if (b == '\n') ' ' else b)))))
					$at = $at + len + 2
					# A string can go on over lines.
					match inside.find_last_index(|b| b == '\n') {
						Ok(last) => {
							$line = $line + inside.count_if(|b| b == '\n')
							$line_start = $at - 1 - len + last + 1
						}
						Err(_) => {}
					}
				}
				Err(_) => {
					$out = $out.append(here(Unclosed))
					$at = bytes.len()
				}
			}
		} else if starts_at(bytes, $at, ['%', '%']) {
			$at = $at + bytes.drop_first($at).keep_while(|b| b != '\n').len()
		} else if starts_at(bytes, $at, ['-', '-', '>']) {
			$out = $out.append(here(Arrow))
			$at = $at + 3
		} else {
			sign = match byte {
				'[' => Ok(Open)
				']' => Ok(Close)
				',' => Ok(Comma)
				';' => Ok(Break)
				_ => Err(None)
			}
			match sign {
				Ok(what) => {
					$out = $out.append(here(what))
					$at = $at + 1
				}
				Err(_) => {
					end = word_end(bytes, $at)
					$out = $out.append(here(Word(Str.from_utf8_lossy(bytes.sublist({ start: $at, len: end - $at })))))
					$at = end
				}
			}
		}
	}
	$out.append({ what: Break, line: $line, col: 1 })
}

starts_at : List(U8), U64, List(U8) -> Bool
starts_at = |bytes, at, mark| bytes.sublist({ start: at, len: mark.len() }) == mark

word_end : List(U8), U64 -> U64
word_end = |bytes, start| {
	var $at = start
	while $at < bytes.len() {
		byte = bytes.get($at) ?? 0
		if byte == '#' {
			match Letters.name_at(bytes.sublist({ start: $at + 1, len: 12 })) {
				Ok(name) => {
					$at = $at + name.count_utf8_bytes() + 2
				}
				Err(_) => {
					$at = $at + 1
				}
			}
		} else if byte <= ' ' or ['"', '[', ']', ',', ';'].contains(byte) or starts_at(bytes, $at, ['%', '%']) or starts_at(bytes, $at, ['-', '-', '>']) {
			return $at
		} else {
			$at = $at + 1
		}
	}
	$at
}

end_of_line : List(Token), U64 -> U64
end_of_line = |all, at| {
	var $at = at
	while $at < all.len() and token(all, $at).what != Break {
		$at = $at + 1
	}
	$at
}

## Where the statements start, after `xychart` and its direction.
header : List(Token) -> (U64, Bool)
header = |all| {
	first = all.find_first_index(|t| t.what != Break) ?? 0
	next = token(all, first + 1)
	if is_word(next, "horizontal") {
		(first + 2, Bool.True)
	} else if is_word(next, "vertical") {
		(first + 2, Bool.False)
	} else {
		(first + 1, Bool.False)
	}
}

Part : [
	Title(Str),
	XAxis({ title : Str, data : [Auto, Names(List(Str)), Span(XyParse.Ends)] }),
	YAxis({ title : Str, data : [Auto, Span(XyParse.Ends)] }),
	Plot(XyParse.Plot),
]

## The statement at `at`, and where the next one starts.
statement : List(Token), U64 -> Try({ part : Part, next : U64 }, Fault)
statement = |all, at| {
	first = token(all, at)
	if is_word(first, "title") {
		{ text, next } = text_at(all, at + 1)?
		if text == "" {
			Err({ token: first, text: "`title` has no text." })
		} else if [Comma, Open, Close, Arrow].contains(token(all, next).what) {
			Err({ token: token(all, next), text: "Put a title with `${shown_sign(token(all, next))}` in quotes." })
		} else {
			Ok({ part: Title(text), next })
		}
	} else if is_word(first, "x-axis") {
		axis(all, at)
	} else if is_word(first, "y-axis") {
		{ part, next } = axis(all, at)?
		match part {
			XAxis({ title, data: Auto }) => Ok({ part: YAxis({ title, data: Auto }), next })
			XAxis({ title, data: Span(ends) }) => Ok({ part: YAxis({ title, data: Span(ends) }), next })
			_ => Err({ token: first, text: "The y-axis has numbers, not names: write a range such as `0 --> 100`." })
		}
	} else if is_word(first, "bar") {
		plot(all, at, Bar)
	} else if is_word(first, "line") {
		plot(all, at, Line)
	} else {
		shown = match first.what {
			Word(word) => word
			Quoted(_) => "\""
			_ => shown_sign(first)
		}
		Err({ token: first, text: "`${shown}` starts no statement of an XY chart: `title`, `x-axis`, `y-axis`, `bar` or `line`." })
	}
}

shown_sign : Token -> Str
shown_sign = |t|
	match t.what {
		Open => "["
		Close => "]"
		Comma => ","
		Arrow => "-->"
		Unclosed => "\""
		_ => "the end of the line"
	}

## A quoted string, or the words up to a sign or the end of the line. `""` stands for neither.
text_at : List(Token), U64 -> Try({ text : Str, next : U64 }, Fault)
text_at = |all, at| {
	first = token(all, at)
	(raw, next) = match first.what {
		Quoted(text) => (text, at + 1)
		Unclosed => return Err({ token: first, text: "A `\"` has no second `\"`." })
		_ => {
			var $words = []
			var $at = at
			while word_of(token(all, $at)).is_ok() {
				$words = $words.append(word_of(token(all, $at)) ?? "")
				$at = $at + 1
			}
			(Str.join_with($words, " "), $at)
		}
	}
	text = Letters.read(raw).map_err(|message| { token: first, text: message })?
	Ok({ text, next })
}

word_of : Token -> Try(Str, [None])
word_of = |t|
	match t.what {
		Word(word) => Ok(word)
		_ => Err(None)
	}

number_at : List(Token), U64 -> Try(F64, Fault)
number_at = |all, at| {
	t = token(all, at)
	match t.what {
		Word(word) => Scale.read(word).map_err(|text| { token: t, text })
		Quoted(_) => Err({ token: t, text: "A number is missing before this text." })
		_ => Err({ token: t, text: "A number is missing before ${if (t.what == Break) "the end of the line" else "`${shown_sign(t)}`"}." })
	}
}

## An axis, as an `XAxis`: an optional title, then names in brackets, a range or nothing.
axis : List(Token), U64 -> Try({ part : Part, next : U64 }, Fault)
axis = |all, at| {
	{ next: after_text, text: _ } = text_at(all, at + 1)?
	if token(all, after_text).what == Arrow and word_of(token(all, after_text - 1)).is_ok() and after_text > at + 1 {
		# The last word before the arrow is the first number of the range.
		words_end = after_text - 1
		{ text: title, next: _ } = text_at(all.take_first(words_end), at + 1)?
		range(all, words_end, title)
	} else {
		{ text: title, next } = text_at(all, at + 1)?
		match token(all, next).what {
			Open => {
				{ items, next: end } = in_brackets(all, next, |i| text_at(all, i))?
				match items.find_first_index(|item| item == "") {
					Ok(_) => Err({ token: token(all, next), text: "A name of the x-axis is empty." })
					Err(_) => Ok({ part: XAxis({ title, data: Names(items) }), next: end })
				}
			}
			Word(_) if token(all, next + 1).what == Arrow => range(all, next, title)
			Break =>
				if title == "" {
					Err({ token: token(all, at), text: "The axis has no title and no data." })
				} else {
					Ok({ part: XAxis({ title, data: Auto }), next })
				}
			_ => Err({ token: token(all, next), text: "After the title of an axis comes a range such as `0 --> 100` or names in `[ ]`." })
		}
	}
}

## The range `low --> high` whose first number is at `at`.
range : List(Token), U64, Str -> Try({ part : Part, next : U64 }, Fault)
range = |all, at, title| {
	low = number_at(all, at)?
	high = number_at(all, at + 2)?
	if Scale.is_same(low, high) {
		Err({ token: token(all, at), text: "The range of the axis is empty: its two numbers are equal." })
	} else {
		Ok({ part: XAxis({ title, data: Span({ low, high }) }), next: at + 3 })
	}
}

plot : List(Token), U64, [Bar, Line] -> Try({ part : Part, next : U64 }, Fault)
plot = |all, at, kind| {
	{ text: name, next } = text_at(all, at + 1)?
	if token(all, next).what != Open {
		return Err({ token: token(all, at), text: "The values of a series are in brackets, such as `[1, 2.5, 3]`." })
	}
	point = |i| {
		value = number_at(all, i)?
		match token(all, i + 1).what {
			Quoted(_) => {
				{ text: label, next: after } = text_at(all, i + 1)?
				Ok({ text: { value, label }, next: after })
			}
			_ => Ok({ text: { value, label: "" }, next: i + 1 })
		}
	}
	{ items: points, next: end } = in_brackets(all, next, point)?
	Ok({ part: Plot({ kind, name, points }), next: end })
}

## The items between the bracket at `at` and its `]`, with commas between them.
in_brackets : List(Token), U64, (U64 -> Try({ text : item, next : U64 }, Fault)) -> Try({ items : List(item), next : U64 }, Fault)
in_brackets = |all, at, item_at| {
	if token(all, at + 1).what == Close {
		return Err({ token: token(all, at), text: "The list in `[ ]` is empty." })
	}
	var $items = []
	var $at = at + 1
	while Bool.True {
		{ text: item, next } = item_at($at)?
		$items = $items.append(item)
		sign = token(all, next)
		match sign.what {
			Comma => {
				$at = next + 1
			}
			Close => return Ok({ items: $items, next: next + 1 })
			Break => return Err({ token: token(all, at), text: "The `[` has no `]` on its line." })
			_ => return Err({ token: sign, text: "A `,` or a `]` is missing here." })
		}
	}
}

read : Str -> [Chart(XyParse.Chart), Faults(List((U64, U64)), List(Str))]
read = |source|
	match XyParse.parse(source) {
		Ok(chart) => Chart(chart)
		Err(faults) => Faults(faults.map(|f| (f.line, f.col)), faults.map(|f| f.text))
	}

no_chart : XyParse.Chart
no_chart = { horizontal: Bool.False, title: "", x_title: "", x: Auto, y_title: "", y: Auto, plots: [] }

bare : List(F64) -> List(XyParse.Point)
bare = |values| values.map(|value| { value, label: "" })

expect read("xychart\n line [+1.3, .6, 2.4, -.34]\n") == Chart({ ..no_chart, plots: [{ kind: Line, name: "", points: bare([1.3, 0.6, 2.4, -0.34]) }] })
expect read("xychart-beta horizontal\n title \"A b\"\n x-axis Year of 3 [a, \"b, c\", d e]\n y-axis \"In $\" -5-->10.5\n bar one [1] LINE \"two\" [2 \"top\", 3]; %% end\n")
	== Chart({
		horizontal: Bool.True,
		title: "A b",
		x_title: "Year of 3",
		x: Names(["a", "b, c", "d e"]),
		y_title: "In $",
		y: Span({ low: -5, high: 10.5 }),
		plots: [{ kind: Bar, name: "one", points: bare([1]) }, { kind: Line, name: "two", points: [{ value: 2, label: "top" }, { value: 3, label: "" }] }],
	})
expect read("xychart\n x-axis 1 --> 3\n y-axis Speed\n bar [1]") == Chart({ ..no_chart, x: Span({ low: 1, high: 3 }), y_title: "Speed", plots: [{ kind: Bar, name: "", points: bare([1]) }] })
expect read("xychart\n x-axis Hours 9 --> 17\n bar [1]") == Chart({ ..no_chart, x_title: "Hours", x: Span({ low: 9, high: 17 }), plots: [{ kind: Bar, name: "", points: bare([1]) }] })

## Two faults, each with its place.
expect read("xychart\n bar [1, x]\n pie\n line [2]\n") == Faults([(2, 10), (3, 2)], ["`x` is not a number such as `12` or `-3.5`.", "`pie` starts no statement of an XY chart: `title`, `x-axis`, `y-axis`, `bar` or `line`."])

## The place is right after a string over two lines.
expect
	match read("xychart\n title \"a\nb\" oops\n") {
		Faults([(3, 4)], _) => Bool.True
		_ => Bool.False
	}
