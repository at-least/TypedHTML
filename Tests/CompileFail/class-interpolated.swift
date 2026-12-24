// error: a Class is a whole literal, as "card", with nothing interpolated: a class chosen at run time is a switch over whole literals, as [wide ? "card-wide" : "card"]
import TypedHTML

let prefix = "cui"
let box = Div(class: ["\(prefix)-skip"], children: [])
