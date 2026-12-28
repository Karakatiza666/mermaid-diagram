## Numbers of a source and the steps of a number axis.
##
## A step is 1, 2 or 5 times a power of ten. The label of a step comes from whole numbers, so
## that 3 times 0.1 is `0.3`.
Scale :: [].{

	Tick : { value : F64, label : Str }

	Axis : { low : F64, high : F64, ticks : List(Tick) }

	## A number such as `12`, `-3.5`, `+.5`. The error is a message.
	read : Str -> Try(F64, Str)
	read = |text| {
		bytes = text.to_utf8()
		sign = bytes.first() == Ok('-')
		digits = if (sign or bytes.first() == Ok('+')) bytes.drop_first(1) else bytes
		(whole, fraction, has_point) = match digits.split_first('.') {
			Ok({ before, after }) => (before, after, Bool.True)
			Err(_) => (digits, [], Bool.False)
		}
		is_digit = |b| b >= '0' and b <= '9'
		if !whole.all(is_digit) or !fraction.all(is_digit) or (whole.is_empty() and fraction.is_empty()) or (has_point and fraction.is_empty()) {
			return Err("`${text}` is not a number such as `12` or `-3.5`.")
		}
		size = F64.from_str("0${Str.from_utf8_lossy(whole)}.${Str.from_utf8_lossy(fraction)}0") ?? F64.infinity
		if size > largest or (size > 0 and size < smallest) {
			Err("`${text}` is not between 1e-100 and 1e100 in size.")
		} else {
			Ok(if (sign and size > 0) -size else size)
		}
	}

	## Whether two numbers are too close for an axis between them.
	is_same : F64, F64 -> Bool
	is_same = |a, b| (a - b).abs() <= a.abs().max(b.abs()) * 1.0e-9

	## An axis from `low` to `high` or a little more: an end that is not `fixed` moves out to
	## the next step. It has about `count` steps, none smaller than `min_step`. Two equal ends
	## that are not fixed move apart.
	axis : { low : F64, high : F64, fixed : Bool, count : U64, min_step : F64 } -> Axis
	axis = |ask| {
		(low, high) =
			if !Scale.is_same(ask.low, ask.high) {
				(ask.low, ask.high)
			} else if ask.low == 0 {
				(0, 1)
			} else {
				(ask.low - ask.low.abs() / 2, ask.high + ask.high.abs() / 2)
			}
		step = step_of(((high - low) / ask.count.to_f64()).max(ask.min_step))
		# The rounding of a division must not lose a step at an end.
		slack = 1.0e-6
		(first, last) =
			if ask.fixed {
				(ceiling(low / step.size - slack), floor(high / step.size + slack))
			} else {
				(floor(low / step.size + slack), ceiling(high / step.size - slack))
			}
		unit = unit_of(step, first.abs().max(last.abs()))
		var $ticks = []
		var $n = first
		while $n <= last {
			$ticks = $ticks.append({ value: value_of(step, $n), label: label_of(step, $n, unit) })
			$n = $n + 1
		}
		if ask.fixed {
			{ low, high, ticks: $ticks }
		} else {
			{ low: value_of(step, first), high: value_of(step, last), ticks: $ticks }
		}
	}
}

largest : F64
largest = 1.0e100

smallest : F64
smallest = 1.0e-100

## `size` is `digit` times 10 to the power `exponent`. `digit` is 1, 2 or 5.
Step : { size : F64, digit : I64, exponent : I64 }

## How the labels of an axis are written: in full, in full with commas, with a letter for a
## power of ten, or as `2e18`.
Unit : [Full, Grouped, Power({ exponent : I64, letter : Str }), Scientific]

floor : F64 -> I64
floor = |x| x.floor_to_i64_try() ?? 0

ceiling : F64 -> I64
ceiling = |x| x.ceiling_to_i64_try() ?? 0

power : I64 -> F64
power = |exponent| {
	var $value = 1.0
	for _ in 0.I64..<exponent.abs() {
		$value = $value * 10
	}
	if (exponent < 0) 1 / $value else $value
}

## The smallest step that is `raw` or more.
step_of : F64 -> Step
step_of = |raw| {
	var $exponent = 0.I64
	while power($exponent) > raw {
		$exponent = $exponent - 1
	}
	while power($exponent + 1) <= raw {
		$exponent = $exponent + 1
	}
	base = power($exponent)
	enough = |digit| digit * base >= raw * (1 - 1.0e-9)
	if enough(1) {
		{ size: base, digit: 1, exponent: $exponent }
	} else if enough(2) {
		{ size: 2 * base, digit: 2, exponent: $exponent }
	} else if enough(5) {
		{ size: 5 * base, digit: 5, exponent: $exponent }
	} else {
		{ size: power($exponent + 1), digit: 1, exponent: $exponent + 1 }
	}
}

value_of : Step, I64 -> F64
value_of = |step, n| {
	whole = (n * step.digit).to_f64()
	if (step.exponent < 0) whole / power(-step.exponent) else whole * power(step.exponent)
}

## The unit for an axis whose largest label is `n` steps.
unit_of : Step, I64 -> Unit
unit_of = |step, n| {
	# The power of ten of the first digit of the largest label.
	top = (n * step.digit).to_str().count_utf8_bytes().to_i64_wrap() - 1 + step.exponent
	letters = [{ exponent: 12, letter: "T" }, { exponent: 9, letter: "B" }, { exponent: 6, letter: "M" }]
	if top >= 15 or step.exponent < -6 {
		Scientific
	} else {
		# At most three decimals after the unit.
		match letters.find_first(|u| top >= u.exponent and step.exponent >= u.exponent - 3) {
			Ok(found) => Power(found)
			# Without a comma up to 9999, so that years look like years.
			Err(_) => if (top >= 4) Grouped else Full
		}
	}
}

label_of : Step, I64, Unit -> Str
label_of = |step, n, unit| {
	digits = n * step.digit
	match unit {
		_ if digits == 0 => "0"
		Full => decimal(digits, step.exponent)
		Grouped => grouped(decimal(digits, step.exponent))
		Power({ exponent, letter }) => "${grouped(decimal(digits, step.exponent - exponent))}${letter}"
		Scientific => scientific(digits, step.exponent)
	}
}

## `digits` times 10 to the power `exponent`, in full.
decimal : I64, I64 -> Str
decimal = |digits, exponent| {
	sign = if (digits < 0) "-" else ""
	all = digits.abs().to_str().concat(Str.repeat("0", exponent.max(0).to_u64_wrap())).to_utf8()
	places = (-exponent).max(0).to_u64_wrap()
	padded = List.repeat('0', (places + 1) - all.len().min(places + 1)).concat(all)
	{ before, others } = padded.split_at(padded.len() - places)
	fraction = without_zeros(others)
	point = if (fraction.is_empty()) "" else "."
	"${sign}${Str.from_utf8_lossy(before)}${point}${Str.from_utf8_lossy(fraction)}"
}

## A decimal number with a comma between thousands.
grouped : Str -> Str
grouped = |number| {
	bytes = number.to_utf8()
	whole = bytes.keep_while(|b| b != '.')
	digits = whole.count_if(|b| b != '-')
	sign = whole.len() - digits
	with_commas = whole.fold_with_index([], |acc, b, i| if (i > sign and (whole.len() - i) % 3 == 0) acc.append(',').append(b) else acc.append(b))
	Str.from_utf8_lossy(with_commas.concat(bytes.drop_first(whole.len())))
}

scientific : I64, I64 -> Str
scientific = |digits, exponent| {
	sign = if (digits < 0) "-" else ""
	all = digits.abs().to_str().to_utf8()
	fraction = without_zeros(all.drop_first(1))
	point = if (fraction.is_empty()) "" else "."
	"${sign}${Str.from_utf8_lossy(all.take_first(1))}${point}${Str.from_utf8_lossy(fraction)}e${(exponent + all.len().to_i64_wrap() - 1).to_str()}"
}

without_zeros : List(U8) -> List(U8)
without_zeros = |digits|
	match digits.find_last_index(|b| b != '0') {
		Ok(i) => digits.take_first(i + 1)
		Err(_) => []
	}

expect ["12", "-3.5", "+1.3", ".98", "-.34", "007"].map(Scale.read) == [Ok(12), Ok(-3.5), Ok(1.3), Ok(0.98), Ok(-0.34), Ok(7)]
expect ["", "-", "1.", ".", "1e5", "1,5", "x", "--1", Str.repeat("9", 400), "0.${Str.repeat("0", 200)}1"].all(|s| Scale.read(s).is_err())
expect Scale.read("-0") == Ok(0)

labels : F64, F64 -> List(Str)
labels = |low, high| Scale.axis({ low, high, fixed: Bool.False, count: 5, min_step: 0 }).ticks.map(|t| t.label)

expect labels(0, 10) == ["0", "2", "4", "6", "8", "10"]
expect labels(0, 0.3) == ["0", "0.1", "0.2", "0.3"]
expect labels(-3.4, 45) == ["-10", "0", "10", "20", "30", "40", "50"]
expect labels(0, 11000) == ["0", "5,000", "10,000", "15,000"]
expect labels(-200000, 100) == ["-200,000", "-150,000", "-100,000", "-50,000", "0", "50,000"]
expect labels(2018, 2023) == ["2018", "2019", "2020", "2021", "2022", "2023"]
expect labels(0, 4500000) == ["0", "1M", "2M", "3M", "4M", "5M"]
expect labels(0, 2.0e18) == ["0", "5e17", "1e18", "1.5e18", "2e18"]
expect labels(0, 3.0e-9) == ["0", "1e-9", "2e-9", "3e-9"]

## A small change of a large number keeps its digits.
expect labels(1000000, 1000004) == ["1,000,000", "1,000,001", "1,000,002", "1,000,003", "1,000,004"]

## Equal values.
expect labels(0, 0) == ["0", "0.2", "0.4", "0.6", "0.8", "1"]
expect labels(-8, -8) == ["-12", "-10", "-8", "-6", "-4"]

## Fixed ends stay, and the steps are between them.
expect {
	a = Scale.axis({ low: 4000, high: 11500, fixed: Bool.True, count: 5, min_step: 0 })
	a.low == 4000 and a.high == 11500 and a.ticks.map(|t| t.label) == ["4,000", "6,000", "8,000", "10,000"]
}

## Every axis holds its values and has 2 to 12 steps, from the smallest to the largest numbers.
expect [1.0e-100, 1.0e-30, 0.007, 1, 3, 999, 123456, 1.0e15, 9.9e99].all(
	|v|
		[(0, v), (-v, 0), (-v, v), (v, v), (v, 1.1 * v), (-v, 100 * v)].all(
			|(low, high)| {
				a = Scale.axis({ low, high, fixed: Bool.False, count: 5, min_step: 0 })
				slack = v * 1.0e-6
				a.low <= low + slack and a.high >= high - slack and a.ticks.len() >= 2 and a.ticks.len() <= 12
			},
		),
)
