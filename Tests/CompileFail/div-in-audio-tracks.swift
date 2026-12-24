// error: Audio takes tracks: [Track], each Track(src: "…")
import TypedHTML

let clip = Audio(resource: .src("/a.mp3"), tracks: [Div(children: [])])
