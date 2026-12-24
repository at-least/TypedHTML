// error: cannot convert value of type 'Div' to expected element type 'Array<any SVGContent>.ArrayLiteralElement' (aka 'any SVGContent')
// names no fix: no init of SVG takes a list of another kind and refuses it, as SVG's elements refuse a value of the wrong type alone (decision 45). Write the Div beside the SVG, the two in one box where CSS lays one over the other, as no element of SVGContent draws words or HTML; words that name the drawing are its SVGTitle
import TypedHTML

let icon = SVG(
  viewBox: ViewBox(minX: 0, minY: 0, width: 24, height: 24), children: [Div(children: [])])
