// error: Audio takes its source as resource: write Audio(resource: .src("…")), or .src(URLValue(text)) for a String made at run time
import TypedHTML

let clip = Audio(src: "/a.mp3", controls: true)
