// error: Video takes its source as resource: write Video(resource: .src("…"))
import TypedHTML

let address: URLValue = "/a.mp4"
let clip = Video(src: address)
