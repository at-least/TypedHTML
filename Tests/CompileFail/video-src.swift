// error: Video takes its source as resource: write Video(resource: .src("…")), or .src(URLValue(text)) for a String made at run time
import TypedHTML

let clip = Video(src: "/a.mp4", controls: true)
