app [main!] {
	cli: platform "https://github.com/roc-lang/basic-cli/releases/download/0.29.0/9WyaGWRAjfxQYBS6Q1BkXR3F1mauDvLUzQDaQmLVAWWC.tar.zst",
	diagram: "../package/main.roc",
}

import cli.OsStr
import cli.Path
import cli.Stderr
import diagram.Diagram

## Draw Mermaid files: `svg in.mmd out.svg [in.mmd out.svg ...]`. A file that does not draw is
## told with the line of each fault, and the exit code is 1.
main! = |args| {
	var $failed = Bool.False
	for pair in args.map(OsStr.display).chunks_of(2) {
		(from, to) = (pair.get(0) ?? "", pair.get(1) ?? "")
		source = Str.from_utf8_lossy(Path.read_bytes!(Path.utf8(from))?)
		match Diagram.svg(source) {
			Ok(svg) => Path.write_bytes!(Path.utf8(to), svg.to_utf8())?
			Err(messages) => {
				$failed = Bool.True
				for message in messages {
					place = match Diagram.locate(source, message) {
						Ok({ line, col }) => ":${line.to_str()}:${col.to_str()}"
						Err(_) => ""
					}
					Stderr.line!("${from}${place}: ${message}")?
				}
			}
		}
	}
	if ($failed) Err(Exit(1)) else Ok({})
}
