## The source of a Gantt chart (`gantt`), read into tasks with a start and an end.
##
## A task without a start starts at the end of the task before it. With `excludes`, such a
## start moves on to a working day, and a length counts only working days.
import Dates
import Letters
import Source

GanttParse :: [].{

	Form : [Bar, Milestone, Marker]

	Task : { name : Str, section : U64, form : Form, state : [Plain, Active, Done], is_critical : Bool, start : I64, end : I64 }

	Interval : { count : U64, unit : Dates.Unit }

	Chart : {
		title : Str,

		## The names of the sections; `section` of a task counts from 1, and 0 is no section.
		sections : List(Str),
		tasks : List(Task),
		axis_format : Try(List(Dates.Token), [Default]),
		interval : Try(Interval, [Default]),
		has_top_axis : Bool,
		first_weekday : I64,
		is_time_only : Bool,

		## The days off between the first and the last task, as day numbers from 1970-01-01.
		days_off : List(I64),
	}

	max_tasks : U64
	max_tasks = 300

	max_steps : U64
	max_steps = 1000

	parse : Str -> Try(Chart, List(Source.Fault))
	parse = |source| {
		all = Source.lines(source)
		first = all.first() ?? { line: 1, col: 1, text: "" }
		lines = [{ ..first, text: first.text.drop_prefix("gantt").trim() }].concat(all.drop_first(1)).keep_if(|l| l.text != "")
		{ settings, raw, faults } = lines.fold({ settings: defaults, raw: [], faults: [] }, read_line)
		if !faults.is_empty() {
			return Err(faults)
		}
		if raw.is_empty() {
			return Err([Source.fault(first, "The chart has no tasks: add a line such as `Design : 2024-01-01, 3d`.")])
		}
		if raw.len() > GanttParse.max_tasks {
			return Err([Source.fault(first, "The chart has ${raw.len().to_str()} tasks. The limit is ${GanttParse.max_tasks.to_str()}.")])
		}
		calendar = calendar_of(settings)?
		tasks = resolve(raw, settings, calendar)?
		{ start, end } = span(tasks)
		match settings.interval {
			Ok({ value: { count, unit }, at }) => {
				size = count.to_f64() * about_ms(unit)
				if (end - start).to_f64() / size > GanttParse.max_steps.to_f64() {
					return Err([Source.fault(at, "This `tickInterval` gives the axis more than ${GanttParse.max_steps.to_str()} steps.")])
				}
			}
			Err(_) => {}
		}
		Ok({
			title: settings.title ?? "",
			sections: settings.sections,
			tasks,
			axis_format: settings.axis_format.map_err(|_| Default),
			interval: settings.interval.map_ok(|i| i.value).map_err(|_| Default),
			has_top_axis: settings.has_top_axis,
			first_weekday: settings.first_weekday,
			is_time_only: Dates.is_time_only(settings.format),
			days_off: days_off(calendar, start, end),
		})
	}

	## The first start and the last end. A chart of one moment gets an hour or a day.
	span : List(Task) -> { start : I64, end : I64 }
	span = |tasks| {
		first = tasks.first().map_ok(|t| t.start) ?? 0
		start = tasks.fold(first, |acc, t| acc.min(t.start))
		end = tasks.fold(first, |acc, t| acc.max(t.end))
		{ start, end: if (end > start) end else start + (if (start.abs() < Dates.day_ms) 3600000 else Dates.day_ms) }
	}

	## The length of a unit, or about it, in milliseconds.
	about_ms : Dates.Unit -> F64
	about_ms = |unit|
		match unit {
			Millisecond => 1
			Second => 1000
			Minute => 60000
			Hour => 3600000
			Day => 86400000
			Week => 604800000
			Month => 2629746000
			Year => 31556952000
		}
}

## A setting of days: its words, and its line.
DayWords : { words : List(Str), at : Source.Line }

Settings : {
	title : Try(Str, [None]),
	format : List(Dates.Token),
	format_text : Str,
	axis_format : Try(List(Dates.Token), [None]),
	interval : Try({ value : GanttParse.Interval, at : Source.Line }, [None]),
	excludes : List(DayWords),
	includes : List(DayWords),
	first_weekday : I64,
	weekend : List(I64),
	has_top_axis : Bool,
	ends_are_inclusive : Bool,
	sections : List(Str),
}

defaults : Settings
defaults = {
	title: Err(None),
	format: [Field("YYYY"), Mark("-"), Field("MM"), Mark("-"), Field("DD")],
	format_text: "YYYY-MM-DD",
	axis_format: Err(None),
	interval: Err(None),
	excludes: [],
	includes: [],
	first_weekday: 0,
	weekend: [6, 0],
	has_top_axis: Bool.False,
	ends_are_inclusive: Bool.False,
	sections: [],
}

## A task as written: `start` is empty when the source has none.
Raw : { name : Str, section : U64, form : GanttParse.Form, state : [Plain, Active, Done], is_critical : Bool, id : Str, start : Str, end : Str, at : Source.Line }

Reading : { settings : Settings, raw : List(Raw), faults : List(Source.Fault) }

read_line : Reading, Source.Line -> Reading
read_line = |reading, line| {
	{ settings, raw, .. } = reading
	set = |next| { ..reading, settings: next }
	bad = |text| { ..reading, faults: reading.faults.append(Source.fault(line, text)) }
	setting = |name| Source.after_word(line.text, name)
	keyword = ["title", "dateFormat", "axisFormat", "tickInterval", "excludes", "includes", "inclusiveEndDates", "topAxis", "todayMarker", "section", "click"].find_first(|k| setting(k).is_ok()) ?? ""
	value = setting(keyword) ?? ""
	if keyword != "" and value == "" and keyword != "inclusiveEndDates" and keyword != "topAxis" {
		return bad("`${keyword}` has no value.")
	}
	match keyword {
		"title" =>
			match Letters.read(value) {
				_ if settings.title.is_ok() => bad("A second `title`: a chart has one.")
				Ok(title) => set({ ..settings, title: Ok(title) })
				Err(text) => bad(text)
			}
		"dateFormat" =>
			match Dates.input_format(value) {
				Ok(format) => set({ ..settings, format, format_text: value })
				Err(text) => bad(text)
			}
		"axisFormat" =>
			match Dates.output_format(value) {
				Ok(format) => set({ ..settings, axis_format: Ok(format) })
				Err(text) => bad(text)
			}
		"tickInterval" =>
			match interval_of(value) {
				Ok(interval) => set({ ..settings, interval: Ok({ value: interval, at: line }) })
				Err(_) => bad("`${value}` is no interval such as `1day` or `2week`.")
			}
		"excludes" => set({ ..settings, excludes: settings.excludes.append({ words: day_words(value), at: line }) })
		"includes" => set({ ..settings, includes: settings.includes.append({ words: day_words(value), at: line }) })
		"inclusiveEndDates" if value == "" => set({ ..settings, ends_are_inclusive: Bool.True })
		"topAxis" if value == "" => set({ ..settings, has_top_axis: Bool.True })
		"todayMarker" =>
			if value == "off" {
				reading
			} else {
				bad("Not supported: a marker for the current date, because a drawing does not depend on the time. Write `todayMarker off`, or mark a date with a `vert` task.")
			}
		"section" =>
			match Letters.read(value) {
				Ok(name) => set({ ..settings, sections: settings.sections.append(name) })
				Err(text) => bad(text)
			}
		"click" => bad("Not supported: `click` (a link or a call).")
		_ =>
			match (weekday_of(setting("weekday") ?? ""), setting("weekend").map_ok(|w| w.with_ascii_lowercased()) ?? "") {
				(Ok(first_weekday), _) => set({ ..settings, first_weekday })
				(_, "friday") => set({ ..settings, weekend: [5, 6] })
				(_, "saturday") => set({ ..settings, weekend: [6, 0] })
				_ =>
					match task_of(line, settings.sections.len()) {
						Ok(task) => { ..reading, raw: raw.append(task) }
						Err(text) => bad(text)
					}
			}
	}
}

day_words : Str -> List(Str)
day_words = |value| value.replace_each(",", " ").replace_each("\t", " ").split_on(" ").keep_if(|w| w != "")

weekday_of : Str -> Try(I64, [None])
weekday_of = |word|
	match Dates.weekdays.find_first_index(|name| name.caseless_ascii_equals(word)) {
		Ok(i) => Ok(i.to_i64_wrap())
		Err(_) => Err(None)
	}

interval_of : Str -> Try(GanttParse.Interval, [None])
interval_of = |text| {
	digits = Str.from_utf8_lossy(text.to_utf8().keep_while(|b| b >= '0' and b <= '9'))
	unit = match text.drop_prefix(digits) {
		"millisecond" => Ok(Millisecond)
		"second" => Ok(Second)
		"minute" => Ok(Minute)
		"hour" => Ok(Hour)
		"day" => Ok(Day)
		"week" => Ok(Week)
		"month" => Ok(Month)
		_ => Err(None)
	}?
	count = U64.from_str(digits).map_err(|_| None)?
	if (count == 0 or count > 100000 or digits.starts_with("0")) Err(None) else Ok({ count, unit })
}

task_of : Source.Line, U64 -> Try(Raw, Str)
task_of = |line, section| {
	{ before, after } = line.text.split_first(":").map_err(|_| "`${line.text}` is no statement of a Gantt chart. A task has a `:` and then its dates.")?
	name = Letters.read(before)?
	items = after.split_on(",").map(|item| item.trim())
	tags = items.keep_while(|item| ["active", "done", "crit", "milestone", "vert"].contains(item))
	rest = items.drop_first(tags.len())
	tagged = |tag| tags.contains(tag)
	(id, start, end) = match rest {
		[only] => ("", "", only)
		[from, to] => ("", from, to)
		[own_id, from, to] => (own_id, from, to)
		[] => ("", "", "")
		_ => return Err("A task has at most an id, a start and an end after its tags.")
	}
	if name == "" {
		Err("The task has no name.")
	} else if end == "" {
		Err("The task `${name}` has no end: give it a length such as `3d` or a date.")
	} else if (rest.len() >= 2 and start == "") or (rest.len() == 3 and id == "") {
		Err("The task `${name}` has an empty item between two `,`.")
	} else if tagged("done") and tagged("active") {
		Err("The task `${name}` is `done` and `active`: take one.")
	} else if tagged("vert") and tagged("milestone") {
		Err("The task `${name}` is `vert` and `milestone`: take one.")
	} else {
		Ok({
			name,
			section,
			form: if (tagged("vert")) Marker else if (tagged("milestone")) Milestone else Bar,
			state: if (tagged("done")) Done else if (tagged("active")) Active else Plain,
			is_critical: tagged("crit"),
			id,
			start,
			end,
			at: line,
		})
	}
}

## The days off: weekdays from 0 for Sunday, and day numbers. A day of `works` is no day off.
Calendar : { weekdays : List(I64), days : List(I64), works : List(I64), works_weekdays : List(I64) }

calendar_of : Settings -> Try(Calendar, List(Source.Fault))
calendar_of = |settings| {
	read_days = |start, all|
		all.fold_try(
			start,
			|acc, { words, at }|
				words.fold_try(
					acc,
					|found, word|
						if word.caseless_ascii_equals("weekends") {
							Ok({ ..found, weekdays: found.weekdays.concat(settings.weekend) })
						} else {
							match weekday_of(word) {
								Ok(weekday) => Ok({ ..found, weekdays: found.weekdays.append(weekday) })
								Err(_) => {
									date = Dates.parse(settings.format, word).on_err(|_| Dates.parse(defaults.format, word))
									match date {
										Ok(time) if found.days.len() < max_named_days => Ok({ ..found, days: found.days.append(time.div_floor_by(Dates.day_ms)) })
										Ok(_) => Err([Source.fault(at, "The chart names more than ${max_named_days.to_str()} days in `excludes` or `includes`.")])
										Err(_) => Err([Source.fault(at, "`${word}` is no day: write a date in the `dateFormat`, a weekday such as `sunday`, or `weekends`.")])
									}
								}
							}
						},
				),
		)
	none = { weekdays: [], days: [] }
	off = read_days(none, settings.excludes)?
	on = read_days(none, settings.includes)?
	Ok({ weekdays: off.weekdays, days: off.days, works: on.days, works_weekdays: on.weekdays })
}

max_named_days : U64
max_named_days = 400

is_off : Calendar, I64 -> Bool
is_off = |calendar, day| {
	weekday = (day + 4).mod_by(7)
	(calendar.weekdays.contains(weekday) or calendar.days.contains(day)) and !calendar.works.contains(day) and !calendar.works_weekdays.contains(weekday)
}

has_days_off : Calendar -> Bool
has_days_off = |calendar| !calendar.weekdays.is_empty() or !calendar.days.is_empty()

## The days off that a chart shows, when it is not longer than about a year.
days_off : Calendar, I64, I64 -> List(I64)
days_off = |calendar, start, end| {
	first = start.div_floor_by(Dates.day_ms)
	last = (end - 1).div_floor_by(Dates.day_ms)
	var $out = []
	if has_days_off(calendar) and last - first <= 370 {
		for day in first..=last {
			if is_off(calendar, day) {
				$out = $out.append(day)
			}
		}
	}
	$out
}

## The most days that a task with `excludes` goes on for.
max_days : I64
max_days = 3660

## The end of the task that starts at `start` and has `ms` milliseconds of working days.
work_end : Calendar, I64, I64 -> Try(I64, [TooLong])
work_end = |calendar, start, ms| {
	if !has_days_off(calendar) or ms <= 0 {
		return Ok(start + ms)
	}
	var $time = start
	var $rest = ms
	for _ in 0.I64..<max_days {
		day = $time.div_floor_by(Dates.day_ms)
		next = (day + 1) * Dates.day_ms
		if !is_off(calendar, day) {
			if $rest <= next - $time {
				return Ok($time + $rest)
			}
			$rest = $rest - (next - $time)
		}
		$time = next
	}
	Err(TooLong)
}

## `time`, or the start of the first working day after it.
work_start : Calendar, I64 -> Try(I64, [TooLong])
work_start = |calendar, time| {
	var $day = time.div_floor_by(Dates.day_ms)
	first = $day
	while has_days_off(calendar) and is_off(calendar, $day) {
		$day = $day + 1
		if $day - first > max_days {
			return Err(TooLong)
		}
	}
	Ok(if ($day == first) time else $day * Dates.day_ms)
}

Times : { start : I64, end : I64 }

## The starts and ends of all tasks. A task can name one that comes later in the source, so the
## tasks are gone through until none is waiting.
resolve : List(Raw), Settings, Calendar -> Try(List(GanttParse.Task), List(Source.Fault))
resolve = |raw, settings, calendar| {
	named = raw.map_with_index(|task, i| (task.id, i)).keep_if(|(id, _)| id != "")
	ids = Dict.from_list(named)
	if ids.len() < named.len() {
		twice = raw.map_with_index(|task, i| (task, i)).find_first(|(task, i)| task.id != "" and ids.get(task.id) != Ok(i)).map_ok(|(task, _)| task)
		match twice {
			Ok(task) => return Err([Source.fault(task.at, "Two tasks have the id `${task.id}`.")])
			Err(_) => {}
		}
	}
	var $times = List.repeat(Err(Waiting), raw.len())
	var $faults = []
	var $waiting = raw.map_with_index(|task, i| (task, i))
	while !$waiting.is_empty() {
		before = $waiting.len()
		var $still = []
		for (task, i) in $waiting {
			match times_of(task, i, $times, ids, settings, calendar) {
				Ok(times) => {
					$times = $times.set(i, Ok(times)) ?? $times
				}
				Err(Waiting) => {
					$still = $still.append((task, i))
				}
				Err(Bad(text)) => {
					$faults = $faults.append(Source.fault(task.at, text))
				}
			}
		}
		$waiting = $still
		if $waiting.len() == before {
			# No task has moved: those left wait for each other, or for a task with a fault.
			if $faults.is_empty() {
				names = Str.join_with($waiting.take_first(5).map(|(task, _)| "`${task.name}`"), ", ")
				at = $waiting.first().map_ok(|(task, _)| task.at) ?? { line: 1, col: 1, text: "" }
				$faults = [Source.fault(at, "These tasks wait for each other: ${names}.")]
			}
			$waiting = []
		}
	}
	if $faults.is_empty() {
		Ok(
			List.map2(
				raw,
				$times,
				|task, found| {
					times = found ?? { start: 0, end: 0 }
					{ name: task.name, section: task.section, form: task.form, state: task.state, is_critical: task.is_critical, start: times.start, end: times.end }
				},
			),
		)
	} else {
		Err($faults)
	}
}

times_of : Raw, U64, List(Try(Times, [Waiting, Bad(Str)])), Dict(Str, U64), Settings, Calendar -> Try(Times, [Waiting, Bad(Str)])
times_of = |task, i, times, ids, settings, calendar| {
	too_long = |_| Bad("With `excludes`, the task `${task.name}` goes on for more than ${max_days.to_str()} days.")
	format = settings.format
	# The times of the tasks named after `after` or `until`.
	named = |text| {
		words = text.split_on(" ").keep_if(|w| w != "")
		if words.is_empty() {
			return Err(Bad("The task `${task.name}` names no other task after `after` or `until`."))
		}
		words.map_try(
			|id|
				match ids.get(id) {
					Ok(other) => times.get(other) ?? Err(Waiting)
					Err(_) => Err(Bad("No task has the id `${id}`."))
				},
		)
	}
	start =
		if task.start == "" {
			if i == 0 {
				return Err(Bad("The first task `${task.name}` needs a start, such as a date in the format `${settings.format_text}`."))
			}
			previous = (times.get(i - 1) ?? Err(Waiting))?
			work_start(calendar, previous.end).map_err(too_long)?
		} else {
			match Source.after_word(task.start, "after") {
				Ok(others) => {
					found = named(others)?
					latest = found.fold(found.first().map_ok(|t| t.end) ?? 0, |acc, t| acc.max(t.end))
					work_start(calendar, latest).map_err(too_long)?
				}
				Err(_) => Dates.parse(format, task.start).map_err(|_| Bad("The start `${task.start}` is no date in the format `${settings.format_text}`, and no `after` with ids."))?
			}
		}
	end = match Source.after_word(task.end, "until") {
		Ok(others) => {
			found = named(others)?
			found.fold(found.first().map_ok(|t| t.start) ?? 0, |acc, t| acc.min(t.start))
		}
		Err(_) =>
			match Dates.parse(format, task.end) {
				Ok(time) => if (settings.ends_are_inclusive) time + Dates.day_ms else time
				Err(_) => {
					{ amount, unit } = Dates.length(task.end).map_err(|_| Bad("The end `${task.end}` is no date in the format `${settings.format_text}`, no length such as `3d`, and no `until` with ids."))?
					if (unit == Month or unit == Year) and amount.rem_by(1) != 0 {
						return Err(Bad("The length `${task.end}` is not whole: a month or a year has no fixed number of days."))
					}
					moved = Dates.add(start, amount, unit).map_err(|_| Bad("The task `${task.name}` ends after the year 9999."))?
					work_end(calendar, start, moved - start).map_err(too_long)?
				}
			}
	}
	if (end < start) Err(Bad("The task `${task.name}` ends before it starts.")) else Ok({ start, end })
}

## The tasks as `name start end` with dates, or the messages with their lines.
read : Str -> List(Str)
read = |source| {
	date = |time| Dates.print([Field("m"), Mark("-"), Field("d")], time)
	hour = |time| if (time.mod_by(Dates.day_ms) == 0) "" else Dates.print([Mark("T"), Field("H"), Mark(":"), Field("M")], time)
	match GanttParse.parse(source) {
		Ok(chart) => chart.tasks.map(|t| "${t.name} ${date(t.start)}${hour(t.start)} ${date(t.end)}${hour(t.end)}")
		Err(faults) => faults.map(|f| "${f.line.to_str()}: ${f.text}")
	}
}

expect read("gantt\n A :a1, 2014-01-01, 30d\n B :after a1, 20d\n section S\n C :2014-01-12, 12d\n D : 24d\n")
	== ["A 01-01 01-31", "B 01-31 02-20", "C 01-12 01-24", "D 01-24 02-17"]

## The table of the docs: `after` the latest end, `until` the earliest start, also of later tasks.
expect read("gantt\n apple :a, 2017-07-20, 1w\n banana :crit, b, 2017-07-23, 1d\n cherry :active, c, after b a, 1d\n kiwi :d, 2017-07-20, until b c\n fig: until z\n plum: z, 2017-07-25, 2017-07-26\n")
	== ["apple 07-20 07-27", "banana 07-23 07-24", "cherry 07-27 07-28", "kiwi 07-20 07-23", "fig 07-23 07-25", "plum 07-25 07-26"]

## 2014-01-06 is a Monday.
expect read("gantt\n excludes weekends\n A :2014-01-06, 5d\n B :2d\n C :1w\n D: 2014-01-06, 2014-01-20\n")
	== ["A 01-06 01-11", "B 01-13 01-15", "C 01-15 01-24", "D 01-06 01-20"]
expect read("gantt\n excludes weekends 2014-01-07\n excludes thursday\n includes 2014-01-11\n weekend friday\n A :2014-01-06, 4d\n") == ["A 01-06 01-13"]
expect read("gantt\n inclusiveEndDates\n A :2014-01-06, 2014-01-07\n") == ["A 01-06 01-08"]
expect read("gantt\n dateFormat HH:mm\n A : milestone, m1, 17:49, 2m\n B : 1.5h\n C: 0d") == ["A 01-01T17:49 01-01T17:51", "B 01-01T17:51 01-01T19:21", "C 01-01T19:21 01-01T19:21"]
expect read("gantt\n A : 3d\n") == ["2: The first task `A` needs a start, such as a date in the format `YYYY-MM-DD`."]
expect read("gantt\n A : a, after b, 3d\n B: b, after a, 3d\n C: c, 2024-01-01, 1d") == ["2: These tasks wait for each other: `A`, `B`."]
expect read("gantt\n excludes monday, tuesday wednesday,thursday friday weekends\n A : 2024-01-01, 3d\n") == ["3: With `excludes`, the task `A` goes on for more than 3660 days."]
