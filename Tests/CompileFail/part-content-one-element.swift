// error: type 'Card' does not conform to protocol 'FlowPart'
// names no fix: a protocol requirement not met: an unavailable default `content` is not taken as the witness (tried)
import TypedHTML

struct Card: FlowPart {
  var content: Div { Div(children: ["card"]) }
}
