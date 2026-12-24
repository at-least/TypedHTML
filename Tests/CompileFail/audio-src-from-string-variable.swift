// error: Audio takes its source as resource: write Audio(resource: .src("…")), or .src(URLValue(text)) for a String made at run time
import TypedHTML

let address = "/a.mp3"
let clip = Audio(src: address)
