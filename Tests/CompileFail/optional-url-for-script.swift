// error: value of optional type 'URLValue?' must be unwrapped to a value of type 'URLValue'
// plain: unwrap the optional
import TypedHTML

let bundle: URLValue? = "/app.js"
let app = Script(src: bundle)
