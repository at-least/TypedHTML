// error: SVGTitle is SVG content: put it in SVG, G or Defs
import TypedHTML

let box = Div(children: ["Icon", SVGTitle(text: "Close")])
