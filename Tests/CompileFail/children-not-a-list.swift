// error: cannot convert value of type 'P' to expected argument type '[any Flow]'
// plain: wrap the value in a list
import TypedHTML

let box = Div(children: P(children: ["one"]))
