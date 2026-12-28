## Timelines (`timeline`): the reader and the drawing.
import mermaid.Drawing
import Canvas
import Letters
import Source

Timeline :: [].{

	Period : { name : Str, events : List(Str) }

	## Periods before the first `section` are in a section without a name.
	Section : { name : Str, periods : List(Period) }

	Chart : { title : Str, is_down : Bool, sections : List(Section) }

	max_periods : U64
	max_periods = 100

	max_events : U64
	max_events = 500

	parse : Str -> Try(Chart, List(Source.Fault))
	parse = |source| {
		all = Source.lines(source)
		first = all.first() ?? { line: 1, col: 1, text: "" }
		after_header = first.text.drop_prefix("timeline").trim()
		(is_down, rest) = match (Source.after_word(after_header, "TD"), Source.after_word(after_header, "LR")) {
			(Ok(text), _) => (Bool.True, text)
			(_, Ok(text)) => (Bool.False, text)
			_ => (Bool.False, after_header)
		}
		lines = [{ ..first, text: rest }].concat(all.drop_first(1)).keep_if(|l| l.text != "")
		{ title, sections, faults } = lines.fold({ title: Err(None), sections: [{ name: "", periods: [] }], faults: [] }, read_line)
		periods = sections.join_map(|s| s.periods)
		events = periods.fold(0, |acc, p| acc + p.events.len())
		if !faults.is_empty() {
			Err(faults)
		} else if periods.is_empty() {
			Err([Source.fault(first, "The timeline has no time periods: add a line such as `2002 : LinkedIn`.")])
		} else if periods.len() > Timeline.max_periods or events > Timeline.max_events {
			Err([Source.fault(first, "The timeline has ${periods.len().to_str()} time periods and ${events.to_str()} events. The limits are ${Timeline.max_periods.to_str()} and ${Timeline.max_events.to_str()}.")])
		} else {
			Ok({ title: title ?? "", is_down, sections: sections.drop_if(|s| s.name == "" and s.periods.is_empty()) })
		}
	}

	draw : Chart -> Canvas
	draw = |chart| Canvas.titled(if (chart.is_down) down(chart) else right(chart), chart.title)
}

Reading : { title : Try(Str, [None]), sections : List(Timeline.Section), faults : List(Source.Fault) }

read_line : Reading, Source.Line -> Reading
read_line = |reading, line| {
	bad = |text| { ..reading, faults: reading.faults.append(Source.fault(line, text)) }
	match (Source.after_word(line.text, "title"), Source.after_word(line.text, "section")) {
		(Ok(""), _) => bad("`title` has no text.")
		(Ok(_), _) if reading.title.is_ok() => bad("A second `title`: a chart has one.")
		(Ok(text), _) =>
			match Letters.read(text) {
				Ok(title) => { ..reading, title: Ok(title) }
				Err(message) => bad(message)
			}
		(_, Ok("")) => bad("`section` has no name.")
		(_, Ok(text)) if text.contains(":") => bad("The name of a section ends at a `:`. Write `#colon;` for a `:` in it.")
		(_, Ok(text)) =>
			match Letters.read(text) {
				Ok(name) => { ..reading, sections: reading.sections.append({ name, periods: [] }) }
				Err(message) => bad(message)
			}
		_ =>
			match with_period(reading.sections, line.text) {
				Ok(sections) => { ..reading, sections }
				Err(message) => bad(message)
			}
	}
}

## The sections with the time period of a line, or with more events of the last period when the
## line starts with a `:`.
with_period : List(Timeline.Section), Str -> Try(List(Timeline.Section), Str)
with_period = |sections, text| {
	(name_text, after) = match text.split_first(":") {
		Ok({ before, after: rest }) => (without_comment(before), if (without_comment(before) == before) ":${rest}" else "")
		Err(_) => (without_comment(text), "")
	}
	name = Letters.read(name_text)?
	events = events_of(after)?
	last = sections.last() ?? { name: "", periods: [] }
	if name != "" {
		Ok(sections.drop_last(1).append({ ..last, periods: last.periods.append({ name, events }) }))
	} else if events.is_empty() {
		Ok(sections)
	} else {
		match last.periods.last() {
			Ok(period) => Ok(sections.drop_last(1).append({ ..last, periods: last.periods.drop_last(1).append({ ..period, events: period.events.concat(events) }) }))
			Err(_) => Err("An event needs a time period before it, such as `2002 : LinkedIn`.")
		}
	}
}

## The text before a `#` that starts a comment, and not a name such as `#colon;`.
without_comment : Str -> Str
without_comment = |text| {
	bytes = text.to_utf8()
	found = bytes.map_with_index(|b, i| (b, i)).find_first(|(b, i)| b == '#' and Letters.name_at(bytes.drop_first(i + 1)).is_err())
	match found {
		Ok((_, i)) => Str.from_utf8_lossy(bytes.take_first(i))
		Err(_) => text
	}
}

## The events of `: one : two`. A `:` without a blank after it is a part of the text, but not
## the first one.
events_of : Str -> Try(List(Str), Str)
events_of = |text| {
	if text == "" {
		return Ok([])
	}
	parts = text.replace_each("\t", " ").concat(" ").split_on(": ")
	first = parts.first() ?? ""
	if first != "" {
		return Err("A `:` that starts an event has a blank after it. Write `#colon;` for a `:` in a time period.")
	}
	parts.drop_first(1).map_try(
		|part| {
			event = Letters.read(part)?
			if (event == "") Err("An event has no text after its `:`.") else Ok(event)
		},
	)
}

size : F64
size = 13

line_step : F64
line_step = size * Letters.line_height

pad : F64
pad = 9

## The color of a period: that of its section, or its own in a timeline without sections.
Entry : { ink : Canvas.Ink, period : Timeline.Period }

groups_of : Timeline.Chart -> List({ name : Str, ink : Canvas.Ink, entries : List(Entry) })
groups_of = |chart| {
	is_plain = chart.sections.all(|s| s.name == "")
	chart.sections.map_with_index(
		|section, i| {
			entries = section.periods.map_with_index(|period, n| { ink: Canvas.series(if (is_plain) n else i), period })
			{ name: section.name, ink: Canvas.series(i), entries }
		},
	)
}

height_of : List(Str) -> F64
height_of = |lines| lines.len().to_f64() * line_step + 2 * pad

## A box with lines of text in its middle.
titled_box : Canvas, Drawing.Rect, List(Str), Canvas.Paint, Bool -> Canvas
titled_box = |canvas, rect, lines, paint, bold| {
	drawn = Canvas.shape(canvas, Drawing.rounded_rectangle(rect, 4), paint)
	y = rect.y + rect.height / 2 - (lines.len() - 1).to_f64() * line_step / 2 + 0.36 * size
	Canvas.lines(drawn, lines, { ..Canvas.plain("", rect.x + rect.width / 2, y, size), align: Center, bold })
}

section_box : Canvas, Drawing.Rect, List(Str), Canvas.Ink -> Canvas
section_box = |canvas, rect, lines, ink| {
	drawn = titled_box(canvas, rect, lines, Canvas.filled(Canvas.group), Bool.True)
	Canvas.shape(drawn, Drawing.rectangle({ x: rect.x, y: rect.y + rect.height - 3, width: rect.width, height: 3 }), Canvas.filled(ink))
}

period_box : Canvas, Drawing.Rect, List(Str), Canvas.Ink -> Canvas
period_box = |canvas, rect, lines, ink| titled_box(canvas, rect, lines, { fill: Fill(Canvas.node), stroke: Stroke({ ink, width: 2 }), opacity: 1 }, Bool.False)

## An event: a card with a strip in the color of its period.
event_card : Canvas, Drawing.Rect, List(Str), Canvas.Ink -> Canvas
event_card = |canvas, rect, lines, ink| {
	card = Canvas.shape(canvas, Drawing.rectangle(rect), Canvas.filled(Canvas.group))
	strip = Canvas.shape(card, Drawing.rectangle({ ..rect, width: 4 }), Canvas.filled(ink))
	Canvas.lines(strip, lines, Canvas.plain("", rect.x + 4 + pad, rect.y + pad + line_step / 2 + 0.36 * size, size))
}

dot : Canvas, Canvas.Point, Canvas.Ink -> Canvas
dot = |canvas, at, ink| Canvas.shape(canvas, Drawing.ellipse(at, 5, 5), { fill: Fill(ink), stroke: Stroke({ ink: Canvas.background, width: 2 }), opacity: 1 })

## The events of a period one below the other, from `y`.
cards : Canvas, Entry, { x : F64, y : F64, width : F64 } -> Canvas
cards = |canvas, entry, { x, y, width }|
	entry.period.events.fold(
		{ canvas, y },
		|acc, event| {
			lines = event_lines(event, width)
			height = height_of(lines)
			{ canvas: event_card(acc.canvas, { x, y: acc.y, width, height }, lines, entry.ink), y: acc.y + height + 8 }
		},
	).canvas

event_lines : Str, F64 -> List(Str)
event_lines = |event, width| Letters.wrap(event, size, width - 4 - 2 * pad)

## The height of all events of a period, with the space between them.
cards_height : Timeline.Period, F64 -> F64
cards_height = |period, width| period.events.fold(0, |acc, event| acc + height_of(event_lines(event, width)) + 8) - 8

highest : List(List(Str)) -> F64
highest = |all| all.fold(0, |acc, lines| acc.max(height_of(lines)))

## Periods from left to right: the sections, the periods, the time line, then the events.
right : Timeline.Chart -> Canvas
right = |chart| {
	(width, pitch) = (160, 176)
	groups = groups_of(chart)
	head = |group| Letters.wrap(group.name, size, (pitch * group.entries.len().max(1).to_f64() - (pitch - width) - 2 * pad) / 1.1)
	names = |entry| Letters.wrap(entry.period.name, size, width - 2 * pad)
	has_heads = groups.any(|g| g.name != "")
	period_y = if (has_heads) highest(groups.map(head)) + 12 else 0
	period_height = highest(groups.join_map(|g| g.entries.map(names)))
	axis_y = period_y + period_height + 18
	columns = groups.fold(0.U64, |acc, g| acc + g.entries.len().max(1)).to_f64()
	end = columns * pitch - (pitch - width) + 14
	axis = arrow(Canvas.empty, { x: 0, y: axis_y }, { x: end, y: axis_y })
	groups.fold(
		{ canvas: axis, x: 0 },
		|acc, group| {
			group_width = pitch * group.entries.len().max(1).to_f64()
			headed = if (group.name == "") acc.canvas else section_box(acc.canvas, { x: acc.x, y: 0, width: group_width - (pitch - width), height: period_y - 12 }, head(group), group.ink)
			filled = group.entries.fold(
				{ canvas: headed, x: acc.x },
				|inner, entry| {
					middle = inner.x + width / 2
					below = cards_height(entry.period, width)
					hung = if (below > 0) Canvas.line(inner.canvas, { x: middle, y: axis_y }, { x: middle, y: axis_y + 18 + below }, Canvas.hairline) else inner.canvas
					stem = Canvas.line(hung, { x: middle, y: axis_y - 18 }, { x: middle, y: axis_y }, Canvas.outlined(entry.ink, 2))
					boxed = period_box(stem, { x: inner.x, y: period_y, width, height: period_height }, names(entry), entry.ink)
					dotted = dot(boxed, { x: middle, y: axis_y }, entry.ink)
					{ canvas: cards(dotted, entry, { x: inner.x, y: axis_y + 18, width }), x: inner.x + pitch }
				},
			)
			{ canvas: filled.canvas, x: acc.x + group_width }
		},
	).canvas
}

## Periods from top to bottom: the periods at the left of the time line, the events at its right.
down : Timeline.Chart -> Canvas
down = |chart| {
	(period_width, axis_x, events_x, events_width) = (150, 174, 198, 340)
	names = |entry| Letters.wrap(entry.period.name, size, period_width - 2 * pad)
	row_height = |entry| height_of(names(entry)).max(cards_height(entry.period, events_width))
	groups = groups_of(chart)
	head = |group| Letters.wrap(group.name, size, (events_x + events_width - 2 * pad) / 1.1)
	head_height = |group| if (group.name == "") 0 else height_of(head(group)) + 14
	rows_height = |group| group.entries.fold(0, |acc, e| acc + row_height(e) + 14)
	total = groups.fold(0, |acc, g| acc + head_height(g) + rows_height(g))
	groups.fold(
		{ canvas: arrow(Canvas.empty, { x: axis_x, y: 6 }, { x: axis_x, y: total + 8 }), y: 0 },
		|acc, group| {
			headed = if (group.name == "") acc.canvas else section_box(acc.canvas, { x: 0, y: acc.y, width: events_x + events_width, height: head_height(group) - 14 }, head(group), group.ink)
			group.entries.fold(
				{ canvas: headed, y: acc.y + head_height(group) },
				|inner, entry| {
					height = height_of(names(entry))
					at = { x: axis_x, y: inner.y + height / 2 }
					stem = Canvas.line(inner.canvas, { x: period_width, y: at.y }, at, Canvas.outlined(entry.ink, 2))
					boxed = period_box(stem, { x: 0, y: inner.y, width: period_width, height }, names(entry), entry.ink)
					{ canvas: cards(dot(boxed, at, entry.ink), entry, { x: events_x, y: inner.y, width: events_width }), y: inner.y + row_height(entry) + 14 }
				},
			)
		},
	).canvas
}

## The time line, with an arrow head at its end.
arrow : Canvas, Canvas.Point, Canvas.Point -> Canvas
arrow = |canvas, from, to| {
	pen = Canvas.outlined(Canvas.line_ink, 1.5)
	is_level = from.y == to.y
	side = |out| if (is_level) { x: to.x - 7, y: to.y + out } else { x: to.x + out, y: to.y - 7 }
	Canvas.shape(Canvas.line(canvas, from, to, pen), [MoveTo(side(-5)), LineTo(to), LineTo(side(5))], pen)
}

read : Str -> [Chart(Timeline.Chart), Faults(List(U64), List(Str))]
read = |source|
	match Timeline.parse(source) {
		Ok(chart) => Chart(chart)
		Err(faults) => Faults(faults.map(|f| f.line), faults.map(|f| f.text))
	}

expect read("timeline\n title History\n 2002 : LinkedIn # one\n 2004 : Facebook : Google\n : at 10:30<br>sharp\n 2005 # nothing: here\n")
	== Chart({
		title: "History",
		is_down: Bool.False,
		sections: [{ name: "", periods: [{ name: "2002", events: ["LinkedIn # one"] }, { name: "2004", events: ["Facebook", "Google", "at 10:30\nsharp"] }, { name: "2005", events: [] }] }],
	})
expect read("timeline TD\n section A\n 1 : x\n SECTION B\n section C\n 10#colon;30 : y")
	== Chart({ title: "", is_down: Bool.True, sections: [{ name: "A", periods: [{ name: "1", events: ["x"] }] }, { name: "B", periods: [] }, { name: "C", periods: [{ name: "10:30", events: ["y"] }] }] })
expect read("timeline\n : x\n 10:30 : y\n 1 :\n") == Faults([2, 3, 4], ["An event needs a time period before it, such as `2002 : LinkedIn`.", "A `:` that starts an event has a blank after it. Write `#colon;` for a `:` in a time period.", "An event has no text after its `:`."])
