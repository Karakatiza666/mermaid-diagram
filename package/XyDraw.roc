## The drawing of an XY chart. A chart has a band axis, which has one slot for each point, and a
## value axis. In a vertical chart the band axis runs to the right and the values go up. In a
## horizontal chart the band axis runs down and the values go to the right.
import mermaid.Drawing
import Canvas
import Letters
import Scale
import XyParse

XyDraw :: [].{

	draw : XyParse.Chart -> Canvas
	draw = |chart| {
		plan = plan_of(chart)
		axes = names(grid(Canvas.empty, plan), plan, chart)
		plotted = marks(axes, plan, chart)
		labeled = point_labels(plotted, plan, chart)
		titled_axes = axis_titles(labeled, plan, chart)
		Canvas.titled(legend(titled_axes, plan, chart), chart.title)
	}
}

name_size : F64
name_size = 12

name_line : F64
name_line = name_size * Letters.line_height

legend_size : F64
legend_size = 13

## The measures of the plot. `band` is its length along the band axis, in slots of `slot`
## pixels, and `reach` its length along the value axis.
Plan : {
	horizontal : Bool,
	band : F64,
	reach : F64,
	slots : U64,
	slot : F64,
	bars : U64,
	values : Scale.Axis,
	is_falling : Bool,
	has_names : Bool,
}

plan_of : XyParse.Chart -> Plan
plan_of = |chart| {
	bars = chart.plots.count_if(|p| p.kind == Bar)
	(slots, has_names, name_lines) = match chart.x {
		Names(all) => (all.len(), Bool.True, all.fold(1.U64, |acc, name| acc.max(Letters.wrap(name, name_size, side_width).len())))
		_ => (chart.plots.fold(1, |acc, p| acc.max(p.points.len())), Bool.False, 1)
	}
	count = slots.to_f64()
	band =
		if chart.horizontal {
			# Each slot has room for its bars and its name, as long as the chart is not too high.
			wanted = (bars.to_f64() * 18 + 10).max(name_lines.to_f64() * name_line + 6).max(28)
			(count * wanted).min((count * 3).max(1600)).max(120)
		} else if has_names {
			(count * (name_line + 1)).min(1200).max(600)
		} else {
			600
		}
	{
		horizontal: chart.horizontal,
		band,
		reach: if (chart.horizontal) 520 else 320,
		slots,
		slot: band / count,
		bars,
		values: value_axis(chart, bars > 0),
		is_falling: match chart.y {
			Span({ low, high }) => low > high
			Auto => Bool.False
		},
		has_names,
	}
}

## The widest name beside a horizontal chart, before it goes on in a second line.
side_width : F64
side_width = 180

## The value axis. A range of the source stays as it is, and grows only to hold all values.
## Without one, bars start at zero.
value_axis : XyParse.Chart, Bool -> Scale.Axis
value_axis = |chart, has_bars| {
	all = chart.plots.join_map(|p| p.points.map(|q| q.value))
	first = all.first() ?? 0
	low = all.fold(first, |acc, v| acc.min(v))
	high = all.fold(first, |acc, v| acc.max(v))
	count = 5
	min_step = 0
	match chart.y {
		Span(ends) => {
			(from, to) = (ends.low.min(ends.high), ends.low.max(ends.high))
			is_inside = low >= from and high <= to
			Scale.axis({ low: from.min(low), high: to.max(high), fixed: is_inside, count, min_step })
		}
		Auto =>
			if has_bars {
				Scale.axis({ low: low.min(0), high: high.max(0), fixed: Bool.False, count, min_step })
			} else {
				Scale.axis({ low, high, fixed: Bool.False, count, min_step })
			}
	}
}

## The point that is `along` the band axis and `out` along the value axis, in pixels.
place : Plan, F64, F64 -> Canvas.Point
place = |plan, along, out| if (plan.horizontal) { x: out, y: along } else { x: along, y: plan.reach - out }

## The place of a value on the value axis, in pixels from its start.
out_of : Plan, F64 -> F64
out_of = |plan, value| {
	{ low, high, .. } = plan.values
	# Halves, so that the difference of two large numbers stays finite.
	part = ((value / 2 - low / 2) / (high / 2 - low / 2)).max(0).min(1)
	plan.reach * (if (plan.is_falling) 1 - part else part)
}

middle : Plan, U64 -> F64
middle = |plan, i| (i.to_f64() + 0.5) * plan.slot

grid : Canvas, Plan -> Canvas
grid = |canvas, plan|
	plan.values.ticks.fold(
		canvas,
		|acc, tick| {
			out = out_of(plan, tick.value)
			ruled = Canvas.line(acc, place(plan, 0, out), place(plan, plan.band, out), Canvas.hairline)
			label =
				if plan.horizontal {
					{ ..Canvas.plain(tick.label, out, plan.band + 6 + name_size, name_size), align: Center }
				} else {
					{ ..Canvas.plain(tick.label, -8, plan.reach - out + 0.36 * name_size, name_size), align: End }
				}
			Canvas.text(ruled, label)
		},
	)

## The names of the slots, or the steps of a number axis.
names : Canvas, Plan, XyParse.Chart -> Canvas
names = |canvas, plan, chart|
	match chart.x {
		Names(all) => if (plan.horizontal) side_names(canvas, plan, all) else below_names(canvas, plan, all)
		Span(ends) => band_numbers(canvas, plan, ends)
		Auto => band_numbers(canvas, plan, { low: 1, high: plan.slots.to_f64() })
	}

## The names beside a horizontal chart. When a slot is lower than a line of text, only each
## second, third ... name is there.
side_names : Canvas, Plan, List(Str) -> Canvas
side_names = |canvas, plan, all| {
	every = steps_of(name_line / plan.slot)
	all.fold_with_index(
		canvas,
		|acc, name, i|
			if i % every != 0 {
				acc
			} else {
				wrapped = Letters.wrap(name, name_size, side_width)
				lines = if (wrapped.len().to_f64() * name_line <= plan.slot * every.to_f64()) wrapped else [Letters.flat(name)]
				y = middle(plan, i) - (lines.len() - 1).to_f64() * name_line / 2 + 0.36 * name_size
				Canvas.lines(acc, lines, { ..Canvas.plain("", -8, y, name_size), align: End })
			},
	)
}

## The names below a vertical chart. They are level when each fits its slot in at most three
## lines, else turned by 45 degrees, else upright. When a slot is narrower than a line of text,
## only each second, third ... name is there.
below_names : Canvas, Plan, List(Str) -> Canvas
below_names = |canvas, plan, all| {
	room = plan.slot - 8
	word_fits = |name| name.replace_each("\n", " ").split_on(" ").all(|w| Letters.width(w, name_size) <= room)
	is_level = all.all(|name| word_fits(name) and Letters.wrap(name, name_size, room).len() <= 3)
	turn = if (plan.slot >= name_line * 1.42) -45 else -90
	every = if (is_level) 1 else steps_of(name_line / plan.slot)
	all.fold_with_index(
		canvas,
		|acc, name, i| {
			x = middle(plan, i)
			if is_level {
				Canvas.lines(acc, Letters.wrap(name, name_size, room), { ..Canvas.plain("", x, plan.reach + 8 + name_size, name_size), align: Center })
			} else if i % every != 0 {
				acc
			} else {
				# The end of the text is at the slot, and the middle of its letters on the point.
				shift = if (turn == -45) 0.25 * name_size else 0.36 * name_size
				Canvas.text(acc, { ..Canvas.plain(Letters.flat(name), x + shift, plan.reach + 10 + (if (turn == -45) shift else 0), name_size), align: End, turn })
			}
		},
	)
}

steps_of : F64 -> U64
steps_of = |need| (need.ceiling_to_u64_try() ?? 1).max(1)

## The steps of a number axis along the band: the first point is at `low`, the last at `high`.
band_numbers : Canvas, Plan, XyParse.Ends -> Canvas
band_numbers = |canvas, plan, ends| {
	count = plan.slots
	is_counted = ends.low == 1 and ends.high == count.to_f64()
	first = middle(plan, 0)
	length = plan.band - 2 * first
	(low, high) = (ends.low.min(ends.high), ends.low.max(ends.high))
	ticks =
		if count == 1 {
			# One point: its number is the start of the range.
			match Scale.axis({ low: ends.low, high: ends.low + 1, fixed: Bool.True, count: 1, min_step: 0 }).ticks.first() {
				Ok(tick) if tick.value == ends.low => [tick]
				_ => []
			}
		} else {
			most = if (plan.horizontal) (length / 28).max(1).min(10) else 8
			asked = |steps| Scale.axis({ low, high, fixed: Bool.True, count: steps, min_step: if (is_counted) 1 else 0 }).ticks
			fits = |all| plan.horizontal or Letters.widest(all.map(|t| t.label), name_size) + 12 <= length / all.len().to_f64()
			wide = asked(steps_of(most.min((count - 1).to_f64().max(4))))
			if (fits(wide)) wide else asked(3)
		}
	ticks.fold(
		canvas,
		|acc, tick| {
			along = if (count == 1) first else first + length * ((tick.value / 2 - ends.low / 2) / (ends.high / 2 - ends.low / 2))
			marked = Canvas.line(acc, place(plan, along, 0), place(plan, along, -4), { ..Canvas.outlined(Canvas.line_ink, 1), opacity: 0.6 })
			label =
				if plan.horizontal {
					{ ..Canvas.plain(tick.label, -8, along + 0.36 * name_size, name_size), align: End }
				} else {
					{ ..Canvas.plain(tick.label, along, plan.reach + 8 + name_size, name_size), align: Center }
				}
			Canvas.text(marked, label)
		},
	)
}

## The bars, the line of the axis, then the lines with their markers.
marks : Canvas, Plan, XyParse.Chart -> Canvas
marks = |canvas, plan, chart| {
	zero = base(plan)
	with_bars = chart.plots.fold_with_index(
		canvas,
		|acc, plot, i|
			match plot.kind {
				Bar => Canvas.shape(acc, plot.points.fold_with_index([], |path, point, n| path.concat(bar(plan, bar_place(plan, chart, i, n), zero, out_of(plan, point.value)))), series_paint(i))
				Line => acc
			},
	)
	# Without bars, and with no zero on the axis, the line is where the axis starts.
	is_zero_inside = plan.values.low <= 0 and plan.values.high >= 0
	foot = if (plan.bars > 0 or is_zero_inside) zero else 0
	ruled = Canvas.line(with_bars, place(plan, 0, foot), place(plan, plan.band, foot), Canvas.outlined(Canvas.line_ink, 1))
	chart.plots.fold_with_index(
		ruled,
		|acc, plot, i|
			match plot.kind {
				Bar => acc
				Line => line_marks(acc, plan, plot, i)
			},
	)
}

## Where bars start: at zero, or at the end of the axis that is nearer to it.
base : Plan -> F64
base = |plan| out_of(plan, 0)

## The series after the last color are hollow.
is_hollow : U64 -> Bool
is_hollow = |i| i >= Canvas.series_colors.len()

series_paint : U64 -> Canvas.Paint
series_paint = |i|
	if is_hollow(i) {
		{ fill: Fill(Canvas.background), stroke: Stroke({ ink: Canvas.series(i), width: 2 }), opacity: 1 }
	} else {
		Canvas.filled(Canvas.series(i))
	}

## The start of the bar of series `i` in slot `n`, and its width.
bar_place : Plan, XyParse.Chart, U64, U64 -> { start : F64, width : F64 }
bar_place = |plan, chart, i, n| {
	count = plan.bars.to_f64()
	before = chart.plots.take_first(i).count_if(|p| p.kind == Bar).to_f64()
	pitch = (plan.slot * 0.8 / count).min(44)
	gap = if (pitch >= 6 and count > 1) 2 else 0
	{ start: middle(plan, n) + (before - count / 2) * pitch + gap / 2, width: pitch - gap }
}

## A bar from `zero` to `out`, with two round corners at its end. A value of zero has a bar of
## one pixel, so that it differs from a missing value.
bar : Plan, { start : F64, width : F64 }, F64, F64 -> List(Drawing.Segment)
bar = |plan, { start, width }, zero, out| {
	end = if ((out - zero).abs() >= 1) out else if (zero + 1 <= plan.reach) zero + 1 else zero - 1
	r = (3.F64).min(width / 3).min((end - zero).abs())
	back = if (end > zero) end - r else end + r
	at = |along, outward| place(plan, along, outward)
	stop = start + width
	if width < 3 {
		[MoveTo(at(start, zero)), LineTo(at(start, end)), LineTo(at(stop, end)), LineTo(at(stop, zero)), Close]
	} else {
		[
			MoveTo(at(start, zero)),
			LineTo(at(start, back)),
			Drawing.quarter(at(start, back), at(start, end), at(start + r, end)),
			LineTo(at(stop - r, end)),
			Drawing.quarter(at(stop - r, end), at(stop, end), at(stop, back)),
			LineTo(at(stop, zero)),
			Close,
		]
	}
}

line_marks : Canvas, Plan, XyParse.Plot, U64 -> Canvas
line_marks = |canvas, plan, plot, i| {
	points = plot.points.map_with_index(|point, n| place(plan, middle(plan, n), out_of(plan, point.value)))
	path = points.map_with_index(|p, n| if (n == 0) MoveTo(p) else LineTo(p))
	# Over bars, a border in the color of the background sets the line off.
	bordered = if (plan.bars > 0) Canvas.shape(canvas, path, Canvas.outlined(Canvas.background, 5)) else canvas
	drawn = if (points.len() > 1) Canvas.shape(bordered, path, Canvas.outlined(Canvas.series(i), 2)) else canvas
	# Markers are 24 pixels apart or more.
	every = steps_of(24 / plan.slot)
	points.fold_with_index(drawn, |acc, p, n| if (n % every == 0) marker(acc, p, i) else acc)
}

## The marker of series `i`: its form tells series apart without the color.
marker : Canvas, Canvas.Point, U64 -> Canvas
marker = |canvas, p, i| {
	corner = |x, y| { x: p.x + x, y: p.y + y }
	path = match i % 4 {
		0 => Drawing.ellipse(p, 4.5, 4.5)
		1 => Drawing.rectangle({ x: p.x - 4, y: p.y - 4, width: 8, height: 8 })
		2 => Drawing.polygon([corner(0, -5.5), corner(5.5, 4), corner(-5.5, 4)])
		_ => Drawing.polygon([corner(0, -6), corner(6, 0), corner(0, 6), corner(-6, 0)])
	}
	paint =
		if is_hollow(i) {
			series_paint(i)
		} else {
			{ fill: Fill(Canvas.series(i)), stroke: Stroke({ ink: Canvas.background, width: 1.5 }), opacity: 1 }
		}
	Canvas.shape(canvas, path, paint)
}

## The title of the value axis stands above it, or below in a horizontal chart. The title of
## the band axis is the other way round.
axis_titles : Canvas, Plan, XyParse.Chart -> Canvas
axis_titles = |canvas, plan, chart| {
	size = 13
	b = Canvas.bounds(canvas)
	above = if (plan.horizontal) chart.x_title else chart.y_title
	below = if (plan.horizontal) chart.y_title else chart.x_title
	across = if (plan.horizontal) plan.reach else plan.band
	above_lines = if (above == "") [] else Letters.wrap(above, size, across)
	below_lines = if (below == "") [] else Letters.wrap(below, size, across)
	first = b.top - 10 - (above_lines.len().max(1) - 1).to_f64() * size * Letters.line_height
	# Turned names can go further to the left than the numbers of the value axis.
	left = if (plan.horizontal) b.left else -8 - Letters.widest(plan.values.ticks.map(|t| t.label), name_size)
	with_above = Canvas.lines(canvas, above_lines, Canvas.plain("", left, first, size))
	Canvas.lines(with_above, below_lines, { ..Canvas.plain("", across / 2, b.bottom + 10 + size, size), align: Center })
}

## The named series, below the chart, in the order of the source.
legend : Canvas, Plan, XyParse.Chart -> Canvas
legend = |canvas, plan, chart| {
	entries = chart.plots.map_with_index(|plot, i| { kind: plot.kind, i, name: plot.name }).keep_if(|e| e.name != "")
	across = if (plan.horizontal) plan.reach else plan.band
	key = |kind| if (kind == Bar) 18 else 28
	lines = entries.map(|e| Letters.wrap(e.name, legend_size, across - key(e.kind)))
	high = lines.fold(1.U64, |acc, l| acc.max(l.len()))
	row = high.to_f64() * legend_size * Letters.line_height + 6
	places = Canvas.flow(List.map2(entries, lines, |e, l| key(e.kind) + Letters.widest(l, legend_size) + 20), across + 20, row)
	top = Canvas.bounds(canvas).bottom + 20
	entries.fold_with_index(
		canvas,
		|acc, entry, n| {
			at = places.get(n) ?? { x: 0, y: 0 }
			y = top + at.y
			with_key = match entry.kind {
				Bar => Canvas.shape(acc, Drawing.rounded_rectangle({ x: at.x, y: y - 6, width: 12, height: 12 }, 2), series_paint(entry.i))
				Line => {
					stroke = Canvas.line(acc, { x: at.x, y }, { x: at.x + 22, y }, Canvas.outlined(Canvas.series(entry.i), 2))
					marker(stroke, { x: at.x + 11, y }, entry.i)
				}
			}
			Canvas.lines(with_key, lines.get(n) ?? [], Canvas.plain("", at.x + key(entry.kind), y + 0.36 * legend_size, legend_size))
		},
	)
}

## The texts of single points. A text goes to the first place beside its point where it covers
## no other text and no marker, and as few lines and bars as can be. When no place near the
## point is free, it goes further out, with a line to its point.
point_labels : Canvas, Plan, XyParse.Chart -> Canvas
point_labels = |canvas, plan, chart| {
	tips = chart.plots.join_map(|_| [])
	marked = chart.plots.fold_with_index(
		tips,
		|acc, plot, i|
			acc.concat(
				plot.points.map_with_index(
					|point, n| {
						along = match plot.kind {
							Line => middle(plan, n)
							Bar => {
								b = bar_place(plan, chart, i, n)
								b.start + b.width / 2
							}
						}
						{ at: place(plan, along, out_of(plan, point.value)), label: Letters.flat(point.label), kind: plot.kind }
					},
				),
			),
	)
	labels = marked.keep_if(|m| m.label != "")
	dots = marked.keep_if(|m| m.kind == Line).map(|m| around(m.at, 5))
	soft = segments(plan, chart)
	labels.fold(
		{ canvas, taken: dots },
		|acc, { at, label, .. }| {
			spot = best_spot(plan, at, label, acc.taken, soft)
			led = if (spot.is_far) Canvas.line(acc.canvas, at, spot.anchor, { ..Canvas.outlined(Canvas.line_ink, 1), opacity: 0.6 }) else acc.canvas
			box = Canvas.label_box(spot.label)
			plate = Drawing.rectangle({ x: box.left - 1, y: box.top, width: box.right - box.left + 2, height: box.bottom - box.top })
			plated = if (spot.cost > 0) Canvas.shape(led, plate, { ..Canvas.filled(Canvas.background), opacity: 0.85 }) else led
			{ canvas: Canvas.text(plated, spot.label), taken: acc.taken.append(box) }
		},
	).canvas
}

around : Canvas.Point, F64 -> Canvas.Bounds
around = |p, r| { left: p.x - r, top: p.y - r, right: p.x + r, bottom: p.y + r }

## The boxes that a text covers only when it must: pieces of the lines, and the bars.
segments : Plan, XyParse.Chart -> List(Canvas.Bounds)
segments = |plan, chart|
	chart.plots.map_with_index(|plot, i| (plot, i)).join_map(
		|(plot, i)|
			match plot.kind {
				Bar =>
					plot.points.map_with_index(
						|point, n| {
							b = bar_place(plan, chart, i, n)
							a = place(plan, b.start, base(plan))
							c = place(plan, b.start + b.width, out_of(plan, point.value))
							{ left: a.x.min(c.x), top: a.y.min(c.y), right: a.x.max(c.x), bottom: a.y.max(c.y) }
						},
					)
				Line => {
					points = plot.points.map_with_index(|point, n| place(plan, middle(plan, n), out_of(plan, point.value)))
					List.map2(points, points.drop_first(1), |a, b| (a, b)).join_map(
						|(a, b)|
							[0, 1, 2, 3, 4, 5].map(
								|k| {
									on = |t| { x: a.x + (b.x - a.x) * t / 6, y: a.y + (b.y - a.y) * t / 6 }
									(p, q) = (on(k), on(k + 1))
									{ left: p.x.min(q.x), top: p.y.min(q.y), right: p.x.max(q.x), bottom: p.y.max(q.y) }
								},
							),
					)
				}
			},
	)

Spot : { label : Canvas.Label, anchor : Canvas.Point, is_far : Bool, cost : U64 }

best_spot : Plan, Canvas.Point, Str, List(Canvas.Bounds), List(Canvas.Bounds) -> Spot
best_spot = |plan, at, label, taken, soft| {
	level = 0.36 * name_size
	above = |out| { label: { ..Canvas.plain(label, at.x, at.y - out, name_size), align: Center }, anchor: { x: at.x, y: at.y - out + 4 }, is_far: out > 40, cost: 0 }
	below = |out| { label: { ..Canvas.plain(label, at.x, at.y + out + 2 * level, name_size), align: Center }, anchor: { x: at.x, y: at.y + out - 2 }, is_far: out > 40, cost: 0 }
	right = { label: Canvas.plain(label, at.x + 10, at.y + level, name_size), anchor: at, is_far: Bool.False, cost: 0 }
	left = { label: { ..Canvas.plain(label, at.x - 10, at.y + level, name_size), align: End }, anchor: at, is_far: Bool.False, cost: 0 }
	near = if (plan.horizontal) [right, above(10), below(10), left] else [above(10), below(10), right, left]
	(width, height) = if (plan.horizontal) (plan.reach, plan.band) else (plan.band, plan.reach)
	usable = |spot| {
		box = Canvas.label_box(spot.label)
		# The top and the right are open: the names of the axes are at the left and below.
		(box.left >= 2 or box.left + 2 >= at.x) and box.bottom <= height - 2 and !taken.any(|t| Canvas.overlap(t, box))
	}
	costed = near.keep_if(usable).map(|spot| { ..spot, cost: soft.count_if(|s| Canvas.overlap(s, Canvas.label_box(spot.label))) })
	match costed.fold(
		Err(None),
		|best, spot| match best {
			Ok(b) if b.cost <= spot.cost => best
			_ => Ok(spot)
		},
	) {
		Ok(spot) => spot
		Err(_) => {
			# Further out there is always a free place: above the plot, and above all texts there.
			half = Letters.width(label, name_size) / 2
			x = at.x.max(half + 2).min((width - half).max(half + 2))
			top = taken.fold(0, |acc, t| if (t.left < x + half and t.right > x - half) acc.min(t.top) else acc)
			free = |y| { label: { ..Canvas.plain(label, x, y, name_size), align: Center }, anchor: { x, y: y + 4 }, is_far: Bool.True, cost: 1 }
			close = [24, 40, 56, 72].map(|out| free(at.y - out)).find_first(usable)
			close ?? free(top - 6)
		}
	}
}

## The plan of a source that is a valid chart.
planned : Str, (Plan -> Bool) -> Bool
planned = |source, holds|
	match XyParse.parse(source) {
		Ok(chart) => holds(plan_of(chart))
		Err(_) => Bool.False
	}

## Bars start at zero, and lines do not have to.
expect planned("xychart\n bar [90, 100]", |plan| plan.values.low == 0)
expect planned("xychart\n line [90, 100]", |plan| plan.values.low == 90)

## A range of the source stays, and it grows to hold a value outside it.
expect planned("xychart\n y-axis 3 --> 97\n bar [50]", |plan| plan.values.low == 3 and plan.values.high == 97)
expect planned("xychart\n y-axis 10 --> 20\n line [-5, 32]", |plan| plan.values.low <= -5 and plan.values.high >= 32)

## A range from high to low turns the axis.
expect planned("xychart\n y-axis 10 --> 0\n line [1]", |plan| out_of(plan, 10) == 0 and out_of(plan, 0) == plan.reach)

## The bars of a slot stand side by side and stay in it.
expect {
	source = "xychart\n bar [1, 2]\n line [1, 2]\n bar [1, 2]\n bar [1, 2]"
	match XyParse.parse(source) {
		Ok(chart) => {
			plan = plan_of(chart)
			(a, b, c) = (bar_place(plan, chart, 0, 1), bar_place(plan, chart, 2, 1), bar_place(plan, chart, 3, 1))
			a.start >= plan.slot and a.start + a.width < b.start and b.start + b.width < c.start and c.start + c.width <= 2 * plan.slot
		}
		Err(_) => Bool.False
	}
}
