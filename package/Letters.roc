## Label text: the width of a line in the Inter typeface, line breaks, and the character
## names (`#quot;`) and `<br>` that Mermaid reads in a label.
##
## A width is the sum of the advances without kerning, which is a little more than a browser
## draws. A character that Inter does not have counts as wide as the fallback fonts draw it:
## East Asian 1 em, emoji 1.25 em, a combining mark nothing.
import InterWidths
import Tree

Letters :: [].{

	## The distance between the baselines of two lines, in font sizes.
	line_height : F64
	line_height = 1.25

	## The parts of a line above and below its baseline, in font sizes.
	ascent : F64
	ascent = 0.97
	descent : F64
	descent = 0.25

	width : Str, F64 -> F64
	width = |text, size| thousandths(text.to_utf8()).to_f64() * size / 1000

	## The width of the widest line.
	widest : List(Str), F64 -> F64
	widest = |lines, size| lines.fold(0, |acc, line| acc.max(Letters.width(line, size)))

	## The lines of `text`, broken at `\n` and at blanks so that each is at most `limit` wide. A
	## word that is wider is broken between characters. There is always one line or more.
	wrap : Str, F64, F64 -> List(Str)
	wrap = |text, size, limit| {
		# One em over 1000 000 characters does not overflow.
		most = (limit * 1000 / size).floor_to_u64_try() ?? 0
		text.split_on("\n").join_map(|line| wrap_line(words(line), most))
	}

	## The text on one line, with one blank between words.
	flat : Str -> Str
	flat = |text| Str.join_with(words(text), " ")

	## The text that a label of a source shows: character names are read and `<br>` is a line
	## break. The error is a message.
	read : Str -> Try(Str, Str)
	read = |label| {
		bytes = label.to_utf8()
		var $out = []
		var $at = 0
		while $at < bytes.len() {
			byte = bytes.get($at) ?? 0
			rest = bytes.drop_first($at + 1)
			if byte == '#' {
				match Letters.name_at(rest) {
					Ok(name) => {
						$out = $out.concat(character(name)?.to_utf8())
						$at = $at + name.count_utf8_bytes() + 2
					}
					Err(_) => {
						$out = $out.append(byte)
						$at = $at + 1
					}
				}
			} else if byte == '<' {
				match tag_at(rest) {
					Ok(tag) => {
						name = tag.replace_each("/", "").trim().with_ascii_lowercased()
						if name != "br" {
							return Err("Not supported: HTML in a label: `<${tag}>`. Only `<br>` is read; write `#lt;` for `<`.")
						}
						$out = $out.append('\n')
						$at = $at + tag.count_utf8_bytes() + 2
					}
					Err(_) => {
						$out = $out.append(byte)
						$at = $at + 1
					}
				}
			} else {
				$out = $out.append(byte)
				$at = $at + 1
			}
		}
		lines = Str.from_utf8_lossy($out).split_on("\n").map(|l| Letters.flat(Tree.clean(l.replace_each("\t", " "))))
		text = Str.join_with(lines, "\n").trim()
		if text.count_utf8_bytes() > most_bytes {
			Err("A text is longer than ${most_bytes.to_str()} bytes.")
		} else {
			Ok(text)
		}
	}

	## The name in `name;` at the start of `bytes`, which follow a `#`.
	name_at : List(U8) -> Try(Str, [None])
	name_at = |bytes| {
		name = bytes.take_first(12).keep_while(|b| (b >= 'a' and b <= 'z') or (b >= 'A' and b <= 'Z') or (b >= '0' and b <= '9'))
		if (!name.is_empty() and bytes.get(name.len()) == Ok(';')) Ok(Str.from_utf8_lossy(name)) else Err(None)
	}
}

most_bytes : U64
most_bytes = 500

## The inside of an HTML tag whose `<` is before `bytes`: a letter or `/`, then all up to `>`.
tag_at : List(U8) -> Try(Str, [None])
tag_at = |bytes| {
	first = bytes.first() ?? 0
	inside = bytes.keep_while(|b| b != '>' and b != '<')
	letter = (first >= 'a' and first <= 'z') or (first >= 'A' and first <= 'Z') or first == '/'
	if (letter and bytes.get(inside.len()) == Ok('>')) Ok(Str.from_utf8_lossy(inside)) else Err(None)
}

names : List((Str, Str))
names = [
	("quot", "\""),
	("amp", "&"),
	("lt", "<"),
	("gt", ">"),
	("apos", "'"),
	("nbsp", " "),
	("semi", ";"),
	("colon", ":"),
	("comma", ","),
	("num", "#"),
	("percnt", "%"),
]

character : Str -> Try(Str, Str)
character = |name|
	match names.find_first(|(known, _)| known == name) {
		Ok((_, text)) => Ok(text)
		Err(_) =>
			match U32.from_str(name) {
				Ok(code) if code >= 0x20 and code <= 0x10FFFF and (code < 0xD800 or code > 0xDFFF) => Ok(Str.from_utf8_lossy(encode(code)))
				_ => Err("Not supported: the character name `#${name};`. Write its number, such as `#9829;`.")
			}
	}

encode : U32 -> List(U8)
encode = |code| {
	last = |shift| 0x80 + code.shr_zf_wrap(shift).bitwise_and(0x3F).to_u8_wrap()
	lead = |mark, shift| mark + code.shr_zf_wrap(shift).to_u8_wrap()
	if code < 0x80 {
		[code.to_u8_wrap()]
	} else if code < 0x800 {
		[lead(0xC0, 6), last(0)]
	} else if code < 0x10000 {
		[lead(0xE0, 12), last(6), last(0)]
	} else {
		[lead(0xF0, 18), last(12), last(6), last(0)]
	}
}

words : Str -> List(Str)
words = |line| line.split_on(" ").keep_if(|w| w != "")

## The code point at `at` of valid UTF-8, and how many bytes it takes.
decode : List(U8), U64 -> { code : U32, size : U64 }
decode = |bytes, at| {
	first = (bytes.get(at) ?? 0).to_u32()
	next = |i| (bytes.get(at + i) ?? 0x80).to_u32().bitwise_and(0x3F)
	if first < 0x80 {
		{ code: first, size: 1 }
	} else if first < 0xE0 {
		{ code: first.bitwise_and(0x1F) * 64 + next(1), size: 2 }
	} else if first < 0xF0 {
		{ code: (first.bitwise_and(0x0F) * 64 + next(1)) * 64 + next(2), size: 3 }
	} else {
		{ code: ((first.bitwise_and(0x07) * 64 + next(1)) * 64 + next(2)) * 64 + next(3), size: 4 }
	}
}

## The width of a character, in thousandths of the font size.
advance : U32 -> U64
advance = |code| {
	for block in InterWidths.blocks {
		if code >= block.first {
			match block.widths.get((code - block.first).to_u64()) {
				Ok(found) => return found.to_u64()
				Err(_) => {}
			}
		}
	}
	mark = (code >= 0x300 and code <= 0x36F) or (code >= 0x200B and code <= 0x200F) or (code >= 0xFE00 and code <= 0xFE0F)
	if mark {
		0
	} else if code >= 0x1F000 {
		1250
	} else if code >= 0x1100 {
		1000
	} else {
		InterWidths.missing.to_u64()
	}
}

thousandths : List(U8) -> U64
thousandths = |bytes| {
	var $sum = 0.U64
	var $at = 0
	while $at < bytes.len() {
		{ code, size } = decode(bytes, $at)
		$sum = $sum + advance(code)
		$at = $at + size
	}
	$sum
}

## The words in lines of at most `most` thousandths of the font size.
wrap_line : List(Str), U64 -> List(Str)
wrap_line = |all, most| {
	blank = advance(' ')
	var $lines = []
	var $line = ""
	var $used = 0
	for word in all {
		size = thousandths(word.to_utf8())
		if $line != "" and $used + blank + size <= most {
			$line = "${$line} ${word}"
			$used = $used + blank + size
		} else {
			if $line != "" {
				$lines = $lines.append($line)
			}
			parts = if (size <= most) [word] else pieces(word, most)
			$lines = $lines.concat(parts.drop_last(1))
			$line = parts.last() ?? ""
			$used = thousandths($line.to_utf8())
		}
	}
	$lines.append($line)
}

## A word in parts of at most `most` thousandths, each of one character or more.
pieces : Str, U64 -> List(Str)
pieces = |word, most| {
	bytes = word.to_utf8()
	var $out = []
	var $start = 0
	var $at = 0
	var $used = 0
	while $at < bytes.len() {
		{ code, size } = decode(bytes, $at)
		next = advance(code)
		if $at > $start and $used + next > most {
			$out = $out.append(Str.from_utf8_lossy(bytes.sublist({ start: $start, len: $at - $start })))
			$start = $at
			$used = 0
		}
		$used = $used + next
		$at = $at + size
	}
	$out.append(Str.from_utf8_lossy(bytes.drop_first($start)))
}

expect Letters.width("", 14) == 0
expect Letters.width("AA", 1000) == 1380
expect Letters.width("漢e\u(0301)", 1000) == 1000 + Letters.width("e", 1000)
expect Letters.wrap("one two  three", 10, 45) == ["one two", "three"]
expect Letters.wrap("one\ntwo", 10, 500) == ["one", "two"]
expect Letters.wrap("", 10, 50) == [""]

## A long word is broken, also when nothing fits.
expect Letters.wrap("a iiiiiiiiii b", 10, 14).all(|l| Letters.width(l, 10) <= 14)
expect Letters.wrap("éé", 10, 0) == ["é", "é"]
expect Letters.read("a #quot;b#quot; #9829; &  c<br/>d #1 x#") == Ok("a \"b\" ♥ & c\nd #1 x#")
expect Letters.read("a < b > c") == Ok("a < b > c")
expect Letters.read("#lt;b#gt;") == Ok("<b>")
expect Letters.read("a <b>bold</b>") == Err("Not supported: HTML in a label: `<b>`. Only `<br>` is read; write `#lt;` for `<`.")
expect ["#heart;", "#55296;", "#7;", "#99999999999;"].all(|s| Letters.read(s).is_err())
expect Letters.read(Str.repeat("x", 501)).is_err()

## An emoji is wider than an ideograph, which is as wide as the text is high.
expect Letters.width("\u(1F600)", 100) == 125 and Letters.width("\u(6570)", 100) == 100
