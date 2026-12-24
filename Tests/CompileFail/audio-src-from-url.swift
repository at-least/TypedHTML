// error: Audio takes its source as resource: write Audio(resource: .src("…"))
import TypedHTML

let address: URLValue = "/a.mp3"
let clip = Audio(src: address)
