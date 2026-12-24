// error: Video takes its source as resource: write Video(resource: .src("…")), or .src(URLValue(text)) for a String made at run time
import TypedHTML

let address = "/a.mp4"
let clip = Video(src: address)
