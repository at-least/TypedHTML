// error: Path is SVG content: put it in SVG, G or Defs
import TypedHTML

let box = Div(children: ["Icon", Path(d: "M5 12h14")])
