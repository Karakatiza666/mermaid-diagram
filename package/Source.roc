## The parts of a Mermaid source that every kind of diagram has: its first line, and the
## statements `accTitle` and `accDescr`.
import Tree

Source :: [].{

	## What is wrong with a source, and where: a line and a column (1-based, in bytes).
	Fault : { line : U64, col : U64, text : Str }

	directive : Str
	directive = "A `%%{...}%%` directive is not supported: remove it."

	Access : { source : Str, name : Str, descr : Str, bad : Str, bad_line : U64 }

	## The source without its `accTitle` and `accDescr` lines (each is an empty line, so line
	## numbers stay), which the `mermaid` package does not take, their texts, and a fault of
	## `accDescr {` with its line (0: none).
	access : Str -> Access
	access = |source| {
		var $out = []
		var $name = ""
		var $descr = []
		var $open = 0
		var $bad = ""
		var $bad_line = 0
		var $n = 0
		for line in source.split_on("\n") {
			$n = $n + 1
			t = line.trim()
			# The part of the line inside the braces of `accDescr`, when the line has one.
			inside =
				if $open != 0 {
					Ok(t)
				} else if t.starts_with("accDescr") and t.drop_prefix("accDescr").trim().starts_with("{") {
					Ok(t.drop_prefix("accDescr").trim().drop_prefix("{"))
				} else {
					Err(None)
				}
			match inside {
				Ok(part) => {
					match part.split_first("}") {
						Ok({ before, after }) => {
							$descr = $descr.append(before.trim())
							$open = 0
							if after.trim() != "" and $bad_line == 0 {
								$bad = "Text after the `}` of `accDescr`: put it on the next line."
								$bad_line = $n
							}
						}
						Err(_) => {
							$descr = $descr.append(part.trim())
							if $open == 0 {
								$open = $n
							}
						}
					}
					$out = $out.append("")
				}
				Err(_) =>
					if t.starts_with("accTitle:") {
						$name = Tree.clean(t.drop_prefix("accTitle:").trim())
						$out = $out.append("")
					} else if t.starts_with("accDescr:") {
						$descr = $descr.append(t.drop_prefix("accDescr:").trim())
						$out = $out.append("")
					} else {
						$out = $out.append(line)
					}
			}
		}
		if $open != 0 {
			$bad = "`accDescr {` has no `}`."
			$bad_line = $open
		}
		{ source: Str.join_with($out, "\n"), name: $name, descr: Tree.clean(Str.join_with($descr.keep_if(|s| s != ""), " ")), bad: $bad, bad_line: $bad_line }
	}

	## The number of the first line that is no blank line and no comment.
	header : Str -> Try(U64, [None])
	header = |source|
		source.split_on("\n").fold_with_index(
			Err(None),
			|acc, line, i| {
				t = line.trim()
				match acc {
					Ok(_) => acc
					Err(_) => if (t == "" or (t.starts_with("%%") and !t.starts_with("%%{"))) acc else Ok(i + 1)
				}
			},
		)

	## The line `n` with the column of its first byte that is no white space.
	at : List(Str), U64 -> { line : U64, col : U64 }
	at = |all, n| {
		indent = (all.get(n - 1) ?? "").to_utf8().find_first_index(|b| b != ' ' and b != '\t') ?? 0
		{ line: n, col: indent + 1 }
	}

	## The source of a chart with `accTitle` and `accDescr` as `access` reads them: a chart takes
	## them in small and capital letters, and with blanks before the `:`.
	canonical : Str -> Str
	canonical = |source| {
		rewritten = |line|
			["accTitle", "accDescr"].fold(
				line,
				|acc, name|
					match line.trim().drop_prefix_caseless_ascii(name) {
						Ok(rest) if rest.trim_start().starts_with(":") => "${name}${rest.trim_start()}"
						Ok(rest) if name == "accDescr" and rest.trim_start().starts_with("{") => "${name}${rest}"
						_ => acc
					},
			)
		Str.join_with(source.split_on("\n").map(rewritten), "\n")
	}

	Line : { line : U64, col : U64, text : Str }

	## The lines of a chart, trimmed, without blank lines and comments, from the first line that
	## is no comment. A comment starts with `%%`. In a line that starts with a quote it can start
	## only after the quoted text.
	lines : Str -> List(Line)
	lines = |source| {
		all = source.split_on("\n")
		all.map_with_index(
			|raw, i| {
				place = Source.at(all, i + 1)
				{ line: place.line, col: place.col, text: uncommented(raw.trim()) }
			},
		).keep_if(|l| l.text != "")
	}

	fault_at : List(Str), U64, Str -> Fault
	fault_at = |all, n, text| {
		place = Source.at(all, n)
		{ line: place.line, col: place.col, text }
	}

	fault : Line, Str -> Fault
	fault = |place, text| { line: place.line, col: place.col, text }

	## The text after the first word of a line, when that word is `keyword` in small or capital
	## letters.
	after_word : Str, Str -> Try(Str, [None])
	after_word = |text, keyword|
		match text.drop_prefix_caseless_ascii(keyword) {
			Ok(rest) if rest == "" or (rest.to_utf8().first() ?? 0) <= ' ' => Ok(rest.trim())
			_ => Err(None)
		}
}

uncommented : Str -> Str
uncommented = |text| {
	bytes = text.to_utf8()
	quote = bytes.first() ?? 0
	quoted =
		if quote == '"' or quote == '\'' {
			match bytes.drop_first(1).find_first_index(|b| b == quote) {
				Ok(len) => len + 2
				Err(_) => 0
			}
		} else {
			0
		}
	rest = Str.from_utf8_lossy(bytes.drop_first(quoted))
	"${Str.from_utf8_lossy(bytes.take_first(quoted))}${rest.split_on("%%").first() ?? ""}".trim()
}

expect Source.lines("pie\n\n  %% c\n \"a%%b\" : 1 %% d\n") == [{ line: 1, col: 1, text: "pie" }, { line: 4, col: 2, text: "\"a%%b\" : 1" }]
expect Source.canonical("x\n  acctitle : A\nAccDescr {\n accTitle") == "x\naccTitle: A\naccDescr {\n accTitle"
expect ["title a", "TITLE\ta", "title", "titles", "tit"].map(|t| Source.after_word(t, "title")) == [Ok("a"), Ok("a"), Ok(""), Err(None), Err(None)]
