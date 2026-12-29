## Dates and times of a Gantt chart, as milliseconds from 1970-01-01 in UTC: the input formats
## of `dateFormat`, durations, the output formats of `axisFormat` and the steps of the axis.
## Nothing here depends on the clock, the time zone or the language of a machine.
Dates :: [].{

	Time : I64

	## A calendar day. `year` is from 1 to 9999.
	Day : { year : I64, month : I64, day : I64 }

	Unit : [Millisecond, Second, Minute, Hour, Day, Week, Month, Year]

	day_ms : I64
	day_ms = 86400000

	## The number of the day from 1970-01-01.
	day_number : Day -> I64
	day_number = |{ year, month, day }| {
		# A year starts in March here, so that the leap day is its last day.
		(y, m) = if (month <= 2) (year - 1, month + 9) else (year, month - 3)
		y * 365 + y.div_floor_by(4) - y.div_floor_by(100) + y.div_floor_by(400) + (153 * m + 2) // 5 + day - 1 - 719468
	}

	day_of : Time -> Day
	day_of = |time| {
		n = time.div_floor_by(Dates.day_ms) + 719468
		era = n.div_floor_by(146097)
		in_era = n - era * 146097
		year_of_era = (in_era - in_era // 1460 + in_era // 36524 - in_era // 146096) // 365
		in_year = in_era - (365 * year_of_era + year_of_era // 4 - year_of_era // 100)
		m = (5 * in_year + 2) // 153
		month = if (m < 10) m + 3 else m - 9
		{ year: year_of_era + era * 400 + (if (month <= 2) 1 else 0), month, day: in_year - (153 * m + 2) // 5 + 1 }
	}

	## 0 for Sunday to 6 for Saturday.
	weekday : Time -> I64
	weekday = |time| (time.div_floor_by(Dates.day_ms) + 4).mod_by(7)

	weekdays : List(Str)
	weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

	months : List(Str)
	months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

	Token : [Field(Str), Mark(Str)]

	## The parts of a `dateFormat`. The error is a message.
	input_format : Str -> Try(List(Token), Str)
	input_format = |format| {
		var $rest = format
		var $out = []
		while $rest != "" {
			rest = $rest
			field = fields.find_first(|f| rest.starts_with(f)) ?? ""
			if field != "" {
				$out = $out.append(Field(field))
				$rest = $rest.drop_prefix(field)
			} else {
				first = first_character($rest.to_utf8())
				if is_letter(first) and first != "T" {
					return Err("Not supported: `${first}` in the `dateFormat` `${format}`.")
				}
				$out = $out.append(Mark(first))
				$rest = $rest.drop_prefix(first)
			}
		}
		parts = $out
		has_one = |names| names.any(|name| parts.contains(Field(name)))
		has_year = has_one(["YYYY", "YY", "X", "x"])
		if parts.is_empty() {
			Err("`dateFormat` has no format.")
		} else if !has_year and has_one(["Q", "MMMM", "MMM", "MM", "M", "Do", "DDDD", "DDD", "DD", "D"]) {
			Err("The `dateFormat` `${format}` has no year, so its dates would depend on the current date.")
		} else if has_one(["hh", "h"]) and !has_one(["A", "a"]) {
			Err("The `dateFormat` `${format}` has a 12-hour time without `a` or `A`.")
		} else {
			Ok(parts)
		}
	}

	## Whether a format has only a time of the day. Its dates are on 1970-01-01.
	is_time_only : List(Token) -> Bool
	is_time_only = |format| !["YYYY", "YY", "X", "x"].any(|name| format.contains(Field(name)))

	## The time that `text` names in `format`, all of it.
	parse : List(Token), Str -> Try(Time, [NoDate])
	parse = |format, text| {
		var $rest = text.to_utf8()
		var $f = { year: 1970.I64, month: 1.I64, day: 1.I64, in_year: 0.I64, hour: 0.I64, half: Err(None), minute: 0.I64, second: 0.I64, ms: 0.I64, offset: 0.I64, stamp: Err(None) }
		for part in format {
			match part {
				Mark(mark) => {
					bytes = mark.to_utf8()
					if $rest.take_first(bytes.len()) != bytes {
						return Err(NoDate)
					}
					$rest = $rest.drop_first(bytes.len())
				}
				Field(name) => {
					(changed, len) = read_field(name, $rest, $f)?
					$f = changed
					$rest = $rest.drop_first(len)
				}
			}
		}
		if !$rest.is_empty() {
			return Err(NoDate)
		}
		match $f.stamp {
			Ok(time) => return if (time.abs() <= last_time) Ok(time) else Err(NoDate)
			Err(_) => {}
		}
		hour = match $f.half {
			Ok(shift) => if ($f.hour >= 1 and $f.hour <= 12) $f.hour % 12 + shift else return Err(NoDate)
			Err(_) => $f.hour
		}
		start = Dates.day_number({ year: $f.year, month: $f.month, day: $f.day })
		number = if ($f.in_year > 0) Dates.day_number({ year: $f.year, month: 1, day: 1 }) + $f.in_year - 1 else start
		found = Dates.day_of(number * Dates.day_ms)
		# 31 February is no date.
		if found.year != $f.year or ($f.in_year == 0 and (found.month != $f.month or found.day != $f.day)) or $f.year < 1 {
			Err(NoDate)
		} else {
			Ok(number * Dates.day_ms + ((hour * 60 + $f.minute) * 60 + $f.second) * 1000 + $f.ms - $f.offset * 60000)
		}
	}

	## A length such as `3d` or `1.5h`. The error `NoLength` is for text of another form.
	length : Str -> Try({ amount : F64, unit : Unit }, [NoLength])
	length = |text| {
		bytes = text.to_utf8()
		digits = bytes.keep_while(|b| (b >= '0' and b <= '9') or b == '.')
		unit = match Str.from_utf8_lossy(bytes.drop_first(digits.len())) {
			"ms" => Ok(Millisecond)
			"s" => Ok(Second)
			"m" => Ok(Minute)
			"h" => Ok(Hour)
			"d" => Ok(Day)
			"w" => Ok(Week)
			"M" => Ok(Month)
			"y" => Ok(Year)
			_ => Err(NoLength)
		}?
		if digits.is_empty() or digits.first() == Ok('.') or digits.last() == Ok('.') or digits.count_if(|b| b == '.') > 1 {
			Err(NoLength)
		} else {
			Ok({ amount: F64.from_str(Str.from_utf8_lossy(digits)).map_err(|_| NoLength)?, unit })
		}
	}

	## The time `amount` units after `time`. A month or a year keeps the day of the month, or
	## takes the last day of a shorter month. `Err(TooFar)` is after the year 9999.
	add : Time, F64, Unit -> Try(Time, [TooFar])
	add = |time, amount, unit| {
		whole = amount.min(200000).round_to_i64_try() ?? 0
		moved = match unit {
			Month => add_months(time, whole)
			Year => add_months(time, whole * 12)
			_ => time + ((amount * unit_ms(unit)).min(1.0e15).round_to_i64_try() ?? 0)
		}
		if (moved.abs() > last_time) Err(TooFar) else Ok(moved)
	}

	## The parts of an `axisFormat`. The error is a message.
	output_format : Str -> Try(List(Token), Str)
	output_format = |format| {
		bytes = format.to_utf8()
		var $out = []
		var $at = 0
		while $at < bytes.len() {
			byte = bytes.get($at) ?? 0
			if byte != '%' {
				rest = bytes.drop_first($at).keep_while(|b| b != '%')
				$out = $out.append(Mark(Str.from_utf8_lossy(rest)))
				$at = $at + rest.len()
			} else {
				pad = bytes.get($at + 1) ?? 0
				size = if ([pad].any(|b| b == '-' or b == '_' or b == '0')) 2 else 1
				letter = first_character(bytes.drop_first($at + size))
				name = if (size == 2) "${Str.from_utf8_lossy([pad])}${letter}" else letter
				if !"aAbBcdeHIjmMLpSUwWxXyYZq%".contains(letter) or letter == "" {
					return Err("Not supported: `%${name}` in the `axisFormat` `${format}`.")
				}
				$out = $out.append(if (letter == "%") Mark("%") else Field(name))
				$at = $at + 1 + size
			}
		}
		if ($out.is_empty()) Err("`axisFormat` has no format.") else Ok($out)
	}

	print : List(Token), Time -> Str
	print = |format, time|
		Str.join_with(
			format.map(
				|part|
					match part {
						Mark(mark) => mark
						Field(name) => print_field(name, time)
					},
			),
			"",
		).trim()

	## The start of the unit of `n` that holds `time`: a multiple of `n` milliseconds, seconds,
	## minutes or hours from midnight, `n` days from the day of `origin`, `n` weeks that start on
	## `first_weekday`, or `n` months from January.
	floor : Time, U64, Unit, { origin : Time, first_weekday : I64 } -> Time
	floor = |time, n, unit, { origin, first_weekday }| {
		midnight = |t| t.div_floor_by(Dates.day_ms) * Dates.day_ms
		count = n.to_i64_wrap()
		from = |start, size| start + (time - start).div_floor_by(size) * size
		match unit {
			Millisecond => from(midnight(origin), count)
			Second => from(midnight(origin), count * 1000)
			Minute => from(midnight(origin), count * 60000)
			Hour => from(midnight(origin), count * 3600000)
			Day => from(midnight(origin), count * Dates.day_ms)
			Week => from(midnight(origin) - (Dates.weekday(origin) - first_weekday).mod_by(7) * Dates.day_ms, count * 7 * Dates.day_ms)
			Month => {
				{ year, month, .. } = Dates.day_of(time)
				first_of_month((year * 12 + month - 1).div_floor_by(count) * count)
			}
			Year => first_of_month(Dates.day_of(time).year.div_floor_by(count) * count * 12)
		}
	}
}

## The first character of UTF-8 text, all of its bytes.
first_character : List(U8) -> Str
first_character = |bytes| {
	others = bytes.drop_first(1).keep_while(|b| b >= 0x80 and b < 0xC0)
	Str.from_utf8_lossy(bytes.take_first(1 + others.len()))
}

## The end of the year 9999, and as far before 1970.
last_time : I64
last_time = 253402300799999

## The milliseconds of a unit that is always as long.
unit_ms : Dates.Unit -> F64
unit_ms = |unit|
	match unit {
		Second => 1000
		Minute => 60000
		Hour => 3600000
		Day => 86400000
		Week => 604800000
		_ => 1
	}

first_of_month : I64 -> I64
first_of_month = |n| Dates.day_number({ year: n.div_floor_by(12), month: n.mod_by(12) + 1, day: 1 }) * Dates.day_ms

add_months : I64, I64 -> I64
add_months = |time, count| {
	{ year, month, day } = Dates.day_of(time)
	first = first_of_month(year * 12 + month - 1 + count)
	next = first_of_month(year * 12 + month + count)
	last_day = (next - first) // Dates.day_ms
	first + (day.min(last_day) - 1) * Dates.day_ms + time.mod_by(Dates.day_ms)
}

is_letter : Str -> Bool
is_letter = |s| s.to_utf8().all(|b| (b >= 'a' and b <= 'z') or (b >= 'A' and b <= 'Z'))

## The fields of `dateFormat`, a longer one before its start.
fields : List(Str)
fields = ["YYYY", "YY", "Q", "MMMM", "MMM", "MM", "M", "Do", "DDDD", "DDD", "DD", "D", "X", "x", "HH", "H", "hh", "h", "A", "a", "mm", "m", "ss", "s", "SSS", "SS", "S", "ZZ", "Z"]

Fields : { year : I64, month : I64, day : I64, in_year : I64, hour : I64, half : Try(I64, [None]), minute : I64, second : I64, ms : I64, offset : I64, stamp : Try(I64, [None]) }

## The number of 1 to `most` digits (`least` or more) at the start, and its length.
digits_at : List(U8), U64, U64 -> Try((I64, U64), [NoDate])
digits_at = |bytes, least, most| {
	digits = bytes.take_first(most).keep_while(|b| b >= '0' and b <= '9')
	if digits.len() < least {
		Err(NoDate)
	} else {
		Ok((I64.from_str(Str.from_utf8_lossy(digits)).map_err(|_| NoDate)?, digits.len()))
	}
}

between : (I64, U64), I64, I64 -> Try((I64, U64), [NoDate])
between = |(n, len), low, high| if (n >= low and n <= high) Ok((n, len)) else Err(NoDate)

read_field : Str, List(U8), Fields -> Try((Fields, U64), [NoDate])
read_field = |name, bytes, f| {
	two = |low, high| between(digits_at(bytes, if (name.count_utf8_bytes() == 2) 2 else 1, 2)?, low, high)
	match name {
		"YYYY" => digits_at(bytes, 4, 4).map_ok(|(year, len)| ({ ..f, year }, len))
		# As in Day.js: 69 to 99 are in the last century.
		"YY" => digits_at(bytes, 2, 2).map_ok(|(n, len)| ({ ..f, year: if (n > 68) 1900 + n else 2000 + n }, len))
		"Q" => between(digits_at(bytes, 1, 1)?, 1, 4).map_ok(|(n, len)| ({ ..f, month: n * 3 - 2 }, len))
		"MM" | "M" => two(1, 12).map_ok(|(month, len)| ({ ..f, month }, len))
		"MMMM" | "MMM" => {
			text = Str.from_utf8_lossy(bytes.take_first(9)).with_ascii_lowercased()
			written = |month| (if (name == "MMM") short(month) else month).with_ascii_lowercased()
			index = Dates.months.find_first_index(|m| text.starts_with(written(m))).map_err(|_| NoDate)?
			Ok(({ ..f, month: index.to_i64_wrap() + 1 }, written(Dates.months.get(index) ?? "").count_utf8_bytes()))
		}
		"DD" | "D" => two(1, 31).map_ok(|(day, len)| ({ ..f, day }, len))
		"Do" => {
			(day, len) = between(digits_at(bytes, 1, 2)?, 1, 31)?
			suffix = Str.from_utf8_lossy(bytes.sublist({ start: len, len: 2 }))
			if (["st", "nd", "rd", "th"].contains(suffix)) Ok(({ ..f, day }, len + 2)) else Err(NoDate)
		}
		"DDDD" | "DDD" => between(digits_at(bytes, if (name == "DDDD") 3 else 1, 3)?, 1, 366).map_ok(|(in_year, len)| ({ ..f, in_year }, len))
		"HH" | "H" => two(0, 23).map_ok(|(hour, len)| ({ ..f, hour }, len))
		"hh" | "h" => two(1, 12).map_ok(|(hour, len)| ({ ..f, hour }, len))
		"A" | "a" => {
			half = Str.from_utf8_lossy(bytes.take_first(2)).with_ascii_lowercased()
			if (half == "am") Ok(({ ..f, half: Ok(0) }, 2)) else if (half == "pm") Ok(({ ..f, half: Ok(12) }, 2)) else Err(NoDate)
		}
		"mm" | "m" => two(0, 59).map_ok(|(minute, len)| ({ ..f, minute }, len))
		"ss" | "s" => two(0, 59).map_ok(|(second, len)| ({ ..f, second }, len))
		"S" => digits_at(bytes, 1, 1).map_ok(|(n, len)| ({ ..f, ms: n * 100 }, len))
		"SS" => digits_at(bytes, 2, 2).map_ok(|(n, len)| ({ ..f, ms: n * 10 }, len))
		"SSS" => digits_at(bytes, 3, 3).map_ok(|(ms, len)| ({ ..f, ms }, len))
		"X" | "x" => {
			text = bytes.keep_while(|b| (b >= '0' and b <= '9') or b == '-' or b == '.')
			value = F64.from_str(Str.from_utf8_lossy(text)).map_err(|_| NoDate)?
			stamp = (if (name == "X") value * 1000 else value).round_to_i64_try().map_err(|_| NoDate)?
			Ok(({ ..f, stamp: Ok(stamp) }, text.len()))
		}
		_ => zone(bytes).map_ok(|(offset, len)| ({ ..f, offset }, len))
	}
}

## `Z`, `+02:00` or `+0200`, in minutes.
zone : List(U8) -> Try((I64, U64), [NoDate])
zone = |bytes| {
	first = bytes.first() ?? 0
	if first == 'Z' {
		Ok((0, 1))
	} else if first != '+' and first != '-' {
		Err(NoDate)
	} else {
		(hours, _) = digits_at(bytes.drop_first(1), 2, 2)?
		skip = if (bytes.get(3) == Ok(':')) 4 else 3
		(minutes, _) = digits_at(bytes.drop_first(skip), 2, 2)?
		size = hours * 60 + minutes
		if (hours > 23 or minutes > 59) Err(NoDate) else Ok((if (first == '-') -size else size, skip + 2))
	}
}

## A name of a month or a weekday in three letters.
short : Str -> Str
short = |name| Str.from_utf8_lossy(name.to_utf8().take_first(3))

print_field : Str, I64 -> Str
print_field = |name, time| {
	{ year, month, day } = Dates.day_of(time)
	in_day = time.mod_by(Dates.day_ms)
	hour = in_day // 3600000
	weekday = Dates.weekday(time)
	in_year = Dates.day_number({ year, month, day }) - Dates.day_number({ year, month: 1, day: 1 })
	(pad, letter) = match name.to_utf8() {
		[mark, _] => (mark, Str.from_utf8_lossy(name.to_utf8().drop_first(1)))
		_ => (if (name == "e") '_' else '0', if (name == "e") "d" else name)
	}
	number = |n, size| {
		text = n.to_str()
		missing = size - text.count_utf8_bytes().min(size)
		"${Str.repeat(if (pad == '-') "" else if (pad == '_') " " else "0", missing)}${text}"
	}
	all = |parts| Str.join_with(parts.map(|p| if (p.starts_with("%")) print_field(p.drop_prefix("%"), time) else p), "")
	month_name = Dates.months.get(month.to_u64_wrap() - 1) ?? ""
	weekday_name = Dates.weekdays.get(weekday.to_u64_wrap()) ?? ""
	match letter {
		"a" => short(weekday_name)
		"A" => weekday_name
		"b" => short(month_name)
		"B" => month_name
		"c" => all(["%a", " ", "%b", " ", "%e", " ", "%H", ":", "%M", ":", "%S", " ", "%Y"])
		"x" => all(["%m", "/", "%d", "/", "%Y"])
		"X" => all(["%H", ":", "%M", ":", "%S"])
		"d" => number(day, 2)
		"H" => number(hour, 2)
		"I" => number((hour + 11) % 12 + 1, 2)
		"j" => number(in_year + 1, 3)
		"m" => number(month, 2)
		"M" => number(in_day // 60000 % 60, 2)
		"L" => number(in_day % 1000, 3)
		"p" => if (hour < 12) "AM" else "PM"
		"S" => number(in_day // 1000 % 60, 2)
		"U" => number((in_year + 7 - weekday) // 7, 2)
		"W" => number((in_year + 7 - (weekday + 6) % 7) // 7, 2)
		"w" => weekday.to_str()
		"y" => number(year.mod_by(100), 2)
		"Y" => number(year, 4)
		"q" => ((month + 2) // 3).to_str()
		_ => "+0000"
	}
}

time_of : Str, Str -> Str
time_of = |format, text|
	match Dates.input_format(format) {
		Ok(parts) =>
			match Dates.parse(parts, text) {
				Ok(time) => Dates.print([Field("Y"), Mark("-"), Field("m"), Mark("-"), Field("d"), Mark(" "), Field("X"), Mark("."), Field("L")], time)
				Err(_) => "no date"
			}
		Err(message) => message
	}

expect time_of("YYYY-MM-DD", "2024-02-29") == "2024-02-29 00:00:00.000"
expect time_of("DD.MM.YY", "31.12.68") == "2068-12-31 00:00:00.000"
expect time_of("Do MMMM YYYY", "1st march 2024") == "2024-03-01 00:00:00.000"
expect time_of("MMM D, YYYY h:mm a", "Jan 9, 2024 12:05 pm") == "2024-01-09 12:05:00.000"
expect time_of("YYYY DDD", "2024 366") == "2024-12-31 00:00:00.000"
expect time_of("YYYY-Q", "2024-3") == "2024-07-01 00:00:00.000"
expect time_of("X", "1410715640.579") == "2014-09-14 17:27:20.579"
expect time_of("x", "1410715640579") == "2014-09-14 17:27:20.579"
expect time_of("YYYY-MM-DDTHH:mm:ss.SSSZ", "2024-01-01T01:30:05.25+02:00") == "no date"
expect time_of("YYYY-MM-DDTHH:mm:ss.SSSZ", "2024-01-01T01:30:05.250+02:00") == "2023-12-31 23:30:05.250"
expect time_of("HH:mm", "17:49") == "1970-01-01 17:49:00.000"
expect [("YYYY-MM-DD", "2023-02-29"), ("YYYY-MM-DD", "2023-13-01"), ("YYYY-MM-DD", "2023-1-01"), ("YYYY-MM-DD", "2023-01-01x"), ("YYYY-MM-DD", ""), ("HH:mm", "24:00"), ("YYYY DDD", "2023 366"), ("x", "999999999999999999999")].all(|(f, t)| time_of(f, t) == "no date")
expect time_of("MM-DD", "") == "The `dateFormat` `MM-DD` has no year, so its dates would depend on the current date."
expect time_of("YYYY年MM月", "2024年03月") == "2024-03-01 00:00:00.000"
expect time_of("YYYY年", "2024x") == "no date"
expect shown("%Y年", "2024-03-05", 0) == "2024年"
expect ["YYYY-gg", "", "hh:mm"].all(|f| Dates.input_format(f).is_err())

## Each day of 800 years has the next number, and the number gives the day.
expect {
	first = Dates.day_number({ year: 1600, month: 1, day: 1 })
	last = Dates.day_number({ year: 2400, month: 1, day: 1 })
	var $good = last - first == 292194
	var $n = first
	while $n < last {
		$good = $good and Dates.day_number(Dates.day_of($n * Dates.day_ms)) == $n
		$n = $n + 97
	}
	$good
}

shown : Str, Str, I64 -> Str
shown = |format, day, ms| {
	time = Dates.parse([Field("YYYY"), Mark("-"), Field("MM"), Mark("-"), Field("DD")], day) ?? 0
	Dates.output_format(format).map_ok(|parts| Dates.print(parts, time + ms)).ok_or("bad")
}

expect shown("%a %A %b %B %d %e|%-d|%_m %H %I %p %j %M %S.%L %w %y %Y %Z %% Q%q", "2024-03-05", 54245006)
	== "Tue Tuesday Mar March 05  5|5| 3 15 03 PM 065 04 05.006 2 24 2024 +0000 % Q1"
expect [0, 43200000].all(|ms| shown("%I", "2024-01-01", ms) == "12")
expect shown("%c", "2024-12-25", 0) == "Wed Dec 25 00:00:00 2024"
expect shown("%x %X", "2024-12-25", 1000) == "12/25/2024 00:00:01"

## 2023 starts on a Sunday, 2024 on a Monday.
expect [("2023-01-01", "01 00"), ("2023-01-02", "01 01"), ("2024-01-01", "00 01"), ("2024-01-07", "01 01"), ("2024-12-31", "52 53")].all(|(day, weeks)| shown("%U %W", day, 0) == weeks)
expect Dates.output_format("%Y %k") == Err("Not supported: `%k` in the `axisFormat` `%Y %k`.")
expect Dates.output_format("%é") == Err("Not supported: `%é` in the `axisFormat` `%é`.")
expect Dates.output_format("%") == Err("Not supported: `%` in the `axisFormat` `%`.")

expect Dates.length("1.5d") == Ok({ amount: 1.5, unit: Day })
expect ["3dX", "d", "3", ".5d", "1.d", "1.2.3d", "-1d", ""].all(|t| Dates.length(t).is_err())

expect {
	day = |year, month, day_of_month| Dates.day_number({ year, month, day: day_of_month }) * Dates.day_ms
	Dates.add(day(2024, 1, 31), 1, Month) == Ok(day(2024, 2, 29))
		and Dates.add(day(2024, 2, 29), 1, Year) == Ok(day(2025, 2, 28))
		and Dates.add(day(2024, 12, 31), 1.5, Day) == Ok(day(2025, 1, 1) + 43200000)
		and Dates.add(day(2024, 1, 1), 9000, Year) == Err(TooFar)
		and Dates.add(0, 1.0e300, Month) == Err(TooFar)
		and Dates.floor(day(2024, 5, 17), 1, Week, { origin: day(2024, 5, 1), first_weekday: 1 }) == day(2024, 5, 13)
		and Dates.floor(day(2024, 5, 17), 3, Month, { origin: 0, first_weekday: 0 }) == day(2024, 4, 1)
}
