## The parts of a Mermaid source that every kind of diagram has: its first line, and the
## statements `accTitle` and `accDescr`.
import Tree

Source :: [].{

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
	at = |lines, n| {
		indent = (lines.get(n - 1) ?? "").to_utf8().find_first_index(|b| b != ' ' and b != '\t') ?? 0
		{ line: n, col: indent + 1 }
	}
}
