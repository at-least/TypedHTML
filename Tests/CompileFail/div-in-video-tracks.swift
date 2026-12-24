// error: Video takes tracks: [Track], each Track(src: "…")
import TypedHTML

let clip = Video(resource: .src("/a.mp4"), tracks: [Div(children: [])])
