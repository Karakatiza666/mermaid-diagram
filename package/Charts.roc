## The kinds of diagram that this package reads and draws itself.
import Canvas
import GanttDraw
import GanttParse
import Letters
import Pie
import Source
import Timeline
import Tree
import XyDraw
import XyParse

Charts :: [].{

	Kind : [XyChart, PieChart, Gantt, TimeLine]

	## The kind of the diagram of `source`, from its first line that is no comment.
	kind : Str -> Try(Kind, [NoChart])
	kind = |source| {
		number = Source.header(source).map_err(|_| NoChart)?
		line = source.split_on("\n").get(number - 1) ?? ""
		first = (line.split_on("%%").first() ?? "").trim().to_utf8().keep_until(|b| b <= ' ' or b == ';')
		match Str.from_utf8_lossy(first) {
			"xychart" | "xychart-beta" => Ok(XyChart)
			"pie" => Ok(PieChart)
			"gantt" => Ok(Gantt)
			"timeline" => Ok(TimeLine)
			_ => Err(NoChart)
		}
	}

	## The drawing, or each fault with its place.
	draw : Kind, Str -> Try(Tree.Svg, List(Source.Fault))
	draw = |found, source| drawing(found, source).map_err(|faults| faults.map(|f| { ..f, text: shortened(f.text) }))
}

## A message on one line, without the middle of a long text of the source.
shortened : Str -> Str
shortened = |text| {
	line = Letters.flat(Tree.clean(text.replace_each("\n", " ")))
	bytes = line.to_utf8()
	if bytes.len() <= 400 {
		line
	} else {
		# Cut between characters: a byte from 0x80 to 0xBF is inside one.
		is_inside = |b| b >= 0x80 and b < 0xC0
		start = bytes.take_first(bytes.take_first(201).find_last_index(|b| !is_inside(b)) ?? 0)
		end = bytes.take_last(180)
		"${Str.from_utf8_lossy(start)} ... ${Str.from_utf8_lossy(end.drop_first(end.keep_while(is_inside).len()))}"
	}
}

expect {
	short = shortened("${Str.repeat("é", 300)} the end")
	short.count_utf8_bytes() < 400 and short.starts_with("éé") and short.ends_with("é the end") and short.contains("é ... é") and shortened("a\nb") == "a b"
}

drawing : Charts.Kind, Str -> Try(Tree.Svg, List(Source.Fault))
drawing = |found, source| {
	if source.count_utf8_bytes() > max_bytes {
		return Err([{ line: 1, col: 1, text: "The diagram is longer than ${max_bytes.to_str()} bytes." }])
	}
	lines = source.split_on("\n")
	match lines.find_first_index(|l| l.trim().starts_with("%%{")) {
		Ok(i) => return Err([Source.fault_at(lines, i + 1, Source.directive)])
		Err(_) => {}
	}
	meta = Source.access(Source.canonical(source))
	if meta.bad_line != 0 {
		return Err([Source.fault_at(lines, meta.bad_line, meta.bad)])
	}
	{ canvas, title, name } = match found {
		XyChart => {
			chart = XyParse.parse(meta.source)?
			{ canvas: XyDraw.draw(chart), title: chart.title, name: "XY chart" }
		}
		PieChart => {
			chart = Pie.parse(meta.source)?
			{ canvas: Pie.draw(chart), title: chart.title, name: "Pie chart" }
		}
		Gantt => {
			chart = GanttParse.parse(meta.source)?
			{ canvas: GanttDraw.draw(chart), title: chart.title, name: "Gantt chart" }
		}
		TimeLine => {
			chart = Timeline.parse(meta.source)?
			{ canvas: Timeline.draw(chart), title: chart.title, name: "Timeline" }
		}
	}
	full = if (title == "") name else "${name}: ${title.replace_each("\n", " ")}"
	Ok(Canvas.finish(canvas, if (meta.name == "") full else meta.name, meta.descr))
}

max_bytes : U64
max_bytes = 200000
