// error: an ID is a literal: write "\(text)" for a String known to be one token; an id made of a row's key is ("row-" as ID).extended(byKey: key)
import TypedHTML

let s = "x"
let field = Input(id: ID(stringLiteral: s))
