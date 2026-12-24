// error: cannot convert return expression of type 'Div' to return type '[any Flow]'
// plain: wrap the value in a list
import TypedHTML

struct Card: FlowPart {
  var content: [any Flow] { Div(children: ["card"]) }
}
