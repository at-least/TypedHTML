// error: value of optional type 'Words?' must be unwrapped to a value of type 'Words'
// plain: unwrap the optional
import TypedHTML

let pageTitle: Words? = "Home"
let head = Head(title: pageTitle)
