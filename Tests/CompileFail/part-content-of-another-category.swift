// error: cannot convert value of type 'Block' to expected element type 'any Phrasing'
// names no fix: a site's own part type: no extension can make every FlowPart unavailably Phrasing
import TypedHTML

struct Block: FlowPart {
  var content: [any Flow] { [Div(children: [])] }
}

struct Wrong: PhrasingPart {
  var content: [any Phrasing] { [Block()] }
}
