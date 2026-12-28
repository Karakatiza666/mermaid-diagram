app [main!] {
	boink: "../../.tmp/boink-diagram/main.roc",
	cli: platform "https://github.com/roc-lang/basic-cli/releases/download/0.29.0/9WyaGWRAjfxQYBS6Q1BkXR3F1mauDvLUzQDaQmLVAWWC.tar.zst",
	diagram: "../../package/main.roc",
}

import cli.OsStr
import cli.Path
import cli.Stdout
import boink.Diagram as Old
import diagram.Diagram

## Compare `Diagram.draw` and `Diagram.locate` with those of the package `packages/diagram` of
## Boink, for each file of the arguments: the tree or the messages must be equal.
main! = |args| {
	var $drawn = 0.U64
	var $failed = 0.U64
	var $different = 0.U64
	for path in args.map(OsStr.display) {
		source = Str.from_utf8_lossy(Path.read_bytes!(Path.utf8(path))?)
		new = Diagram.draw(source)
		places =
			match new {
				Ok(_) => {
					$drawn = $drawn + 1
					Bool.True
				}
				Err(messages) => {
					$failed = $failed + 1
					messages.all(|m| Diagram.locate(source, m) == Old.locate(source, m))
				}
			}
		if new != Old.draw(source) or !places {
			$different = $different + 1
			Stdout.line!("different: ${path}")?
		}
	}
	Stdout.line!("${$drawn.to_str()} drawings and ${$failed.to_str()} lists of errors compared, ${$different.to_str()} different")?
	if ($different == 0) Ok({}) else Err(Exit(1))
}
