## The drawing of a Gantt chart: the names of the tasks at the left, a bar for each task on a
## time axis, and a legend of the states. A state has a sign beside the bar, not only a color.
import mermaid.Drawing
import Canvas
import Dates
import GanttParse
import Letters

GanttDraw :: [].{

	draw : GanttParse.Chart -> Canvas
	draw = |chart| {
		plan = plan_of(chart)
		steps = ticks(chart, plan)
		canvas = Canvas.empty
			|> backdrop(chart, plan)
			|> axis(chart, plan, steps)
			|> rows(chart, plan)
			|> markers(chart, plan)
			|> legend(chart, plan)
		Canvas.titled(canvas, chart.title)
	}
}

size : F64
size = 13

line : F64
line = size * Letters.line_height

axis_size : F64
axis_size = 12

## The length of the time axis.
across : F64
across = 600

Row : { top : F64, height : F64, lines : List(Str), what : [Section, Task(GanttParse.Task)] }

## `left` is where the names start (the axis starts at 0), and `bottom` where the rows end.
Plan : { rows : List(Row), left : F64, bottom : F64, start : I64, end : I64 }

plan_of : GanttParse.Chart -> Plan
plan_of = |chart| {
	bars = chart.tasks.keep_if(|t| t.form != Marker)
	section_rows = |i| {
		name = if (i == 0) "" else chart.sections.get(i - 1) ?? ""
		head = if (name == "") [] else [{ lines: Letters.wrap(name, size, 600), what: Section }]
		head.concat(bars.keep_if(|t| t.section == i).map(|t| { lines: Letters.wrap(t.name, size, 220), what: Task(t) }))
	}
	contents = List.repeat({}, chart.sections.len() + 1).map_with_index(|_, i| section_rows(i)).join()
	placed = contents.fold(
		{ rows: [], y: 0 },
		|acc, { lines, what }| {
			height = (lines.len().to_f64() * line + 9).max(26)
			{ rows: acc.rows.append({ top: acc.y, height, lines, what }), y: acc.y + height }
		},
	)
	widest = contents.fold(0, |acc, { lines, what }| if (what == Section) acc else acc.max(Letters.widest(lines, size)))
	{ start, end } = GanttParse.span(chart.tasks)
	{ rows: placed.rows, left: -(widest + 18), bottom: placed.y, start, end }
}

x_of : Plan, I64 -> F64
x_of = |plan, time| (time - plan.start).to_f64() / (plan.end - plan.start).to_f64() * across

rectangle : F64, F64, F64, F64 -> List(Drawing.Segment)
rectangle = |x, y, width, height| Drawing.rectangle({ x, y, width, height })

## The days off, and a band behind the name of each section.
backdrop : Canvas, GanttParse.Chart, Plan -> Canvas
backdrop = |canvas, chart, plan| {
	# Neighbouring days are one shape.
	runs = chart.days_off.fold(
		[],
		|acc, day|
			match acc.last() {
				Ok({ first, last }) if last + 1 == day => acc.drop_last(1).append({ first, last: day })
				_ => acc.append({ first: day, last: day })
			},
	)
	shaded = runs.fold(
		canvas,
		|acc, { first, last }| {
			x = x_of(plan, first * Dates.day_ms).max(0)
			to = x_of(plan, (last + 1) * Dates.day_ms).min(across)
			Canvas.shape(acc, rectangle(x, 0, to - x, plan.bottom), Canvas.filled(Canvas.group))
		},
	)
	plan.rows.fold(
		shaded,
		|acc, row|
			match row.what {
				Section => Canvas.shape(acc, rectangle(plan.left, row.top, across - plan.left, row.height), Canvas.filled(Canvas.group))
				Task(_) => acc
			},
	)
}

Tick : { x : F64, label : Str }

## The steps of the time axis: those of `tickInterval`, or the shortest of a list whose labels
## stand side by side. With `tickInterval`, a label that has no room is left out, by the rule
## that each second, third ... step has one.
ticks : GanttParse.Chart, Plan -> List(Tick)
ticks = |chart, plan|
	match chart.interval {
		Ok(interval) => {
			all = ticks_of(chart, plan, interval)
			pitch = across * (interval.count.to_f64() * GanttParse.about_ms(interval.unit)) / (plan.end - plan.start).to_f64()
			every = (((widest_label(all) + 14) / pitch).ceiling_to_u64_try() ?? 1).max(1)
			all.map_with_index(|tick, i| if (i % every == 0) tick else { ..tick, label: "" }).keep_if(|tick| tick.label != "" or pitch >= 6)
		}
		Err(_) => {
			fits = |interval| {
				pitch = across * (interval.count.to_f64() * GanttParse.about_ms(interval.unit)) / (plan.end - plan.start).to_f64()
				pitch >= 20 and pitch >= widest_label(ticks_of(chart, plan, interval)) + 14
			}
			ticks_of(chart, plan, intervals.find_first(fits) ?? { count: 5000, unit: Year })
		}
	}

intervals : List(GanttParse.Interval)
intervals = [
	(Millisecond, [1, 2, 5, 10, 20, 50, 100, 200, 500]),
	(Second, [1, 2, 5, 10, 15, 30]),
	(Minute, [1, 2, 5, 10, 15, 30]),
	(Hour, [1, 2, 3, 6, 12]),
	(Day, [1, 2]),
	(Week, [1, 2]),
	(Month, [1, 2, 3, 6]),
	(Year, [1, 2, 5, 10, 20, 50, 100, 200, 500, 1000, 2000]),
].join_map(|(unit, counts)| counts.map(|count| { count, unit }))

widest_label : List(Tick) -> F64
widest_label = |all| all.fold(0, |acc, tick| acc.max(Letters.width(tick.label, axis_size)))

ticks_of : GanttParse.Chart, Plan, GanttParse.Interval -> List(Tick)
ticks_of = |chart, plan, { count, unit }| {
	format = chart.axis_format ?? default_format(chart, unit)
	origin = { origin: plan.start, first_weekday: chart.first_weekday }
	from = Dates.floor(plan.start, count, unit, origin)
	var $time = from
	var $n = 0.U64
	var $out = []
	while $time <= plan.end and $n <= GanttParse.max_steps + 1 {
		if $time >= plan.start {
			$out = $out.append({ x: x_of(plan, $time), label: Dates.print(format, $time) })
		}
		$n = $n + 1
		$time = Dates.add(from, ($n * count).to_f64(), unit) ?? plan.end + 1
	}
	# An interval longer than the chart: the start has the only label.
	if ($out.is_empty()) [{ x: 0, label: Dates.print(format, plan.start) }] else $out
}

## The date, as in Mermaid. Steps shorter than a day add the time.
default_format : GanttParse.Chart, Dates.Unit -> List(Dates.Token)
default_format = |chart, unit| {
	date = [Field("Y"), Mark("-"), Field("m"), Mark("-"), Field("d")]
	minutes = [Field("H"), Mark(":"), Field("M")]
	seconds = [Mark(":"), Field("S")]
	clock = match unit {
		Millisecond => minutes.concat(seconds).concat([Mark("."), Field("L")])
		Second => minutes.concat(seconds)
		_ => minutes
	}
	if chart.is_time_only {
		clock
	} else if [Millisecond, Second, Minute, Hour].contains(unit) {
		date.append(Mark(" ")).concat(clock)
	} else {
		date
	}
}

axis : Canvas, GanttParse.Chart, Plan, List(Tick) -> Canvas
axis = |canvas, chart, plan, steps| {
	# The labels of the upper axis are above the names of the markers.
	lanes = lanes_of(chart, plan).fold(0.U64, |acc, m| acc.max(m.lane + 1))
	top = -8 - lanes.to_f64() * axis_size * Letters.line_height
	ruled = steps.fold(
		canvas,
		|acc, tick| {
			at_line = Canvas.line(acc, { x: tick.x, y: 0 }, { x: tick.x, y: plan.bottom }, Canvas.hairline)
			label = { ..Canvas.plain(tick.label, tick.x, plan.bottom + 7 + axis_size, axis_size), align: Center }
			below = Canvas.text(at_line, label)
			if (chart.has_top_axis) Canvas.text(below, { ..label, y: top }) else below
		},
	)
	Canvas.line(ruled, { x: 0, y: plan.bottom }, { x: across, y: plan.bottom }, Canvas.outlined(Canvas.line_ink, 1))
}

rows : Canvas, GanttParse.Chart, Plan -> Canvas
rows = |canvas, _, plan|
	plan.rows.fold(
		canvas,
		|acc, row| {
			middle = row.top + row.height / 2
			baseline = middle - (row.lines.len() - 1).to_f64() * line / 2 + 0.36 * size
			names = Canvas.plain("", plan.left, baseline, size)
			match row.what {
				Section => Canvas.lines(acc, row.lines, { ..names, bold: Bool.True, x: plan.left + 6 })
				Task(task) => {
					named = Canvas.lines(acc, row.lines, { ..names, align: End, x: -12 })
					from = x_of(plan, task.start)
					to = x_of(plan, task.end)
					if task.form == Milestone {
						x = (from + to) / 2
						signs(diamond(named, { x, y: middle }, task), { x: x + 13, y: middle }, task)
					} else {
						signs(bar(named, from, to, middle, task), { x: to.max(from + 2) + 7, y: middle }, task)
					}
				}
			}
		},
	)

state_ink : GanttParse.Task -> Canvas.Ink
state_ink = |task|
	match task.state {
		Plain => Canvas.series(0)
		Active => Canvas.series(1)
		Done => Canvas.series(3)
	}

critical_ink : Canvas.Ink
critical_ink = Canvas.series(5)

## A bar is 2 pixels long or more. A critical one has a frame.
bar : Canvas, F64, F64, F64, GanttParse.Task -> Canvas
bar = |canvas, from, to, middle, task| {
	width = (to - from).max(2)
	box = |out| Drawing.rounded_rectangle({ x: from - out, y: middle - 7 - out, width: width + 2 * out, height: 14 + 2 * out }, 3 + out)
	framed = if (task.is_critical) Canvas.shape(canvas, box(2.5), { fill: Fill(Canvas.background), stroke: Stroke({ ink: critical_ink, width: 2 }), opacity: 1 }) else canvas
	Canvas.shape(framed, box(0), Canvas.filled(state_ink(task)))
}

diamond : Canvas, Canvas.Point, GanttParse.Task -> Canvas
diamond = |canvas, { x, y }, task| {
	path = |r| Drawing.polygon([{ x, y: y - r }, { x: x + r, y }, { x, y: y + r }, { x: x - r, y }])
	framed = if (task.is_critical) Canvas.shape(canvas, path(11), { fill: Fill(Canvas.background), stroke: Stroke({ ink: critical_ink, width: 2 }), opacity: 1 }) else canvas
	Canvas.shape(framed, path(8), Canvas.filled(state_ink(task)))
}

## The signs of the state, from `at` to the right: a check mark for done, a triangle for active
## and an exclamation mark for critical.
signs : Canvas, Canvas.Point, GanttParse.Task -> Canvas
signs = |canvas, { x, y }, task| {
	pen = Canvas.outlined(Canvas.text_ink, 1.8)
	with_state = match task.state {
		Plain => canvas
		Done => Canvas.shape(canvas, [MoveTo({ x, y }), LineTo({ x: x + 3.5, y: y + 4 }), LineTo({ x: x + 10, y: y - 4 })], pen)
		Active => Canvas.shape(canvas, Drawing.polygon([{ x, y: y - 5 }, { x: x + 9, y }, { x, y: y + 5 }]), Canvas.filled(Canvas.text_ink))
	}
	next = if (task.state == Plain) x + 2 else x + 16
	if task.is_critical {
		stem = Canvas.line(with_state, { x: next, y: y - 6 }, { x: next, y: y + 1.5 }, pen)
		Canvas.line(stem, { x: next, y: y + 3.7 }, { x: next, y: y + 5.5 }, pen)
	} else {
		with_state
	}
}

Marker : { task : GanttParse.Task, x : F64, lane : U64 }

## The `vert` tasks and the height of their names above the rows. From right to left, a name
## that would go over the next line or its name is one lane higher.
lanes_of : GanttParse.Chart, Plan -> List(Marker)
lanes_of = |chart, plan| {
	sorted = chart.tasks.keep_if(|t| t.form == Marker).sort_with(|a, b| if (a.start > b.start) Before else if (a.start < b.start) After else Same)
	sorted.fold(
		[],
		|placed, task| {
			x = x_of(plan, task.start)
			end = x + 5 + Letters.width(marker_name(task), axis_size) + 6
			placed.append({ task, x, lane: placed.fold(0, |high, other| if (other.x < end) high.max(other.lane + 1) else high) })
		},
	)
}

marker_name : GanttParse.Task -> Str
marker_name = |task| "${if (task.is_critical) "! " else ""}${Letters.flat(task.name)}"

## The `vert` tasks: a line over all rows, with the name above.
markers : Canvas, GanttParse.Chart, Plan -> Canvas
markers = |canvas, chart, plan|
	lanes_of(chart, plan).fold(
		canvas,
		|acc, { task, x, lane }| {
			y = -6 - lane.to_f64() * axis_size * Letters.line_height
			ink = if (task.is_critical) critical_ink else Canvas.text_ink
			lined = Canvas.line(acc, { x, y: y - axis_size * 0.8 }, { x, y: plan.bottom }, Canvas.outlined(ink, 2))
			Canvas.text(lined, Canvas.plain(marker_name(task), x + 5, y, axis_size))
		},
	)

## The states that the chart has, when it has more than plain tasks.
legend : Canvas, GanttParse.Chart, Plan -> Canvas
legend = |canvas, chart, plan| {
	bars = chart.tasks.keep_if(|t| t.form != Marker)
	sample = { name: "", section: 0, form: Bar, state: Plain, is_critical: Bool.False, start: 0, end: 0 }
	entries = [
		("Task", sample, bars.any(|t| t.state == Plain and !t.is_critical and t.form == Bar)),
		("Active", { ..sample, state: Active }, bars.any(|t| t.state == Active)),
		("Done", { ..sample, state: Done }, bars.any(|t| t.state == Done)),
		("Critical", { ..sample, is_critical: Bool.True }, bars.any(|t| t.is_critical)),
		("Milestone", { ..sample, form: Milestone }, bars.any(|t| t.form == Milestone)),
	].keep_if(|(_, _, is_used)| is_used)
	# A bar without a sign, and a diamond, are shorter.
	key = |task| if (task.form == Milestone or (task.state == Plain and !task.is_critical)) 28 else if (task.is_critical) 38 else 46
	places = Canvas.flow(entries.map(|(name, task, _)| key(task) + Letters.width(name, size) + 22), across, 24)
	top = plan.bottom + 44
	if bars.all(|t| t.state == Plain and !t.is_critical and t.form == Bar) {
		canvas
	} else {
		entries.fold_with_index(
			canvas,
			|acc, (name, task, _), i| {
				place = places.get(i) ?? { x: 0, y: 0 }
				(x, y) = (place.x, top + place.y)
				drawn = if (task.form == Milestone) diamond(acc, { x: x + 14, y }, task) else bar(acc, x, x + 22, y, task)
				signed = signs(drawn, { x: x + 29, y }, task)
				Canvas.text(signed, Canvas.plain(name, x + key(task), y + 0.36 * size, size))
			},
		)
	}
}

## The steps of the time axis of a source that is a valid chart.
step_labels : Str -> List(Str)
step_labels = |source|
	match GanttParse.parse(source) {
		Ok(chart) => ticks(chart, plan_of(chart)).map(|tick| tick.label)
		Err(_) => ["an error"]
	}

## Labels that have no room are left out, and those that stay are at equal steps.
expect {
	labels = step_labels("gantt\n axisFormat %m-%d\n tickInterval 1day\n A : 2024-01-01, 60d\n")
	places = labels.map_with_index(|label, i| (label, i)).keep_if(|(label, _)| label != "").map(|(_, i)| i)
	step = places.get(1) ?? 0
	step > 1 and places.map_with_index(|at, n| at == n * step).all(|is_equal| is_equal)
}

## Without `tickInterval`, each step has a label.
expect !step_labels("gantt\n A : 2024-01-01, 60d\n").any(|label| label == "")
expect !step_labels("gantt\n A : 2024-01-01, 900y\n").any(|label| label == "")
