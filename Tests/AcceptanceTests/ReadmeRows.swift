import TypedHTML

struct Album: Sendable {
  /// Any text: "Side B", "7/1", "曲".
  let key: String
  let title: String
}

func albumID(_ album: Album) -> ID {
  ("album-" as ID).extended(byKey: album.key)
}

func albumRow(_ album: Album) -> Li {
  Li(
    id: albumID(album),
    children: [
      album.title,
      Button(
        type: .button,
        hx: Hx(
          request: .post("/albums/play"), target: .id(albumID(album)), swap: HxSwap(.outerHTML)),
        children: ["Play"]),
    ])
}

/// The album whose row a request is for: htmx sends the id of its target in the header HX-Target.
func albumOfTarget(_ header: String, in albums: [Album]) -> Album? {
  albums.first { ("\(header)" as ID) == albumID($0) }
}
