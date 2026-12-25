import Testing
import TypedHTML

// Decision 39: an id made of a row's key, which is any text of a page's data.

private let card: ID = "card-"

/// The id as an element writes it. No key puts a character that is escaped into it.
private func written(_ id: ID) -> String {
  Div(id: id).render().html.replacing("<div id=\"", with: "").replacing("\"></div>", with: "")
}

@Test(
  arguments: [
    ("Side B", "card-Side_20B"), ("a.b", "card-a_2eb"), ("7/1", "card-7_2f1"),
    ("2026", "card-2026"),
    ("曲", "card-_e6_9b_b2"), ("azAZ09", "card-azAZ09"), ("a-error", "card-a_2derror"),
    ("a_b", "card-a_5fb"), ("", "card-_"), ("_", "card-_5f"), ("\u{0}\u{7F}\n", "card-_00_7f_0a"),
    ("<\"&'>", "card-_3c_22_26_27_3e"), ("a,b", "card-a_2cb"), ("😀", "card-_f0_9f_98_80"),
  ])
func aKeyIsSpelledByItsBytesAfterTheID(key: String, want: String) {
  #expect(written(card.extended(byKey: key)) == want)
}

/// Each pair is one id by an encoding that writes "-" or "_" as it stands, or that compares a text and not its bytes.
@Test(
  arguments: [
    ("Side B", "Side_20B"), ("Side B", "Side-B"), ("a_", "a_5f"), ("a-b", "a_2db"), ("", "_"),
    ("_", "_5f"), ("\u{E9}", "e\u{301}"), ("a", "A"), ("a.b", "a:b"),
  ])
func twoKeysThatACarelessEncodingJoinsGiveTwoIDs(key: String, other: String) {
  #expect(card.extended(byKey: key) != card.extended(byKey: other))
  #expect(written(card.extended(byKey: key)) != written(card.extended(byKey: other)))
}

/// Every key of up to four of the characters that the encoding itself writes, and two that it escapes.
@Test func noTwoKeysGiveOneID() {
  let characters = ["a", "2", "0", "_", "-", " "]
  var keys = [""]
  var last = keys
  for _ in 0..<4 {
    last = last.flatMap { key in characters.map { key + $0 } }
    keys += last
  }
  #expect(keys.count == 1_555)
  #expect(Set(keys.map { written(card.extended(byKey: $0)) }).count == keys.count)
}

private func idOfTwo(_ keys: (String, String)) -> ID {
  card.extended(byKey: keys.0).extended(by: "-").extended(byKey: keys.1)
}

/// Each two rows have one id with nothing between the keys.
@Test(
  arguments: [
    (("1", "12"), ("11", "2")), (("a-", "b"), ("a", "-b")),
  ])
func rowsOfTwoKeysWithAHyphenBetweenHaveTwoIDs(row: (String, String), other: (String, String)) {
  #expect(idOfTwo(row) != idOfTwo(other))
  #expect(written(idOfTwo(row)) != written(idOfTwo(other)))
}

/// Every pair of keys of up to two characters.
@Test func noTwoPairsOfKeysWithAHyphenBetweenGiveOneID() {
  let characters = ["a", "2", "0", "_", "-", " "]
  let keys =
    [""] + characters + characters.flatMap { first in characters.map { first + $0 } }
  let ids = keys.flatMap { first in keys.map { written(idOfTwo((first, $0))) } }
  #expect(ids.count == 1_849)
  #expect(Set(ids).count == ids.count)
}

/// One scalar for each byte that a UTF-8 text may hold.
private let scalarsOfEachByte: [Unicode.Scalar] = {
  let ascii = (0..<0x80).compactMap { Unicode.Scalar($0 as UInt32) }
  let ofTwo = (0x80..<0x800).compactMap { Unicode.Scalar($0 as UInt32) }
  let ofThree = stride(from: 0x800, to: 0x1_0000, by: 0x800).compactMap {
    Unicode.Scalar($0 as UInt32)
  }
  let ofFour = stride(from: 0x1_0000, to: 0x11_0000, by: 0x1_0000).compactMap {
    Unicode.Scalar($0 as UInt32)
  }
  return ascii + ofTwo + ofThree + ofFour
}()

/// Decision 69: `hx-preserve` is written beside an id that is a name in CSS alone. An id that is one letter is the
/// shortest base.
@Test func anIDOfAnyKeyIsANameInCSSAndIsWhatItsSelectorSelects() {
  let bytes = Set(scalarsOfEachByte.flatMap { String($0).utf8 })
  #expect(bytes == Set(0...0xF4).subtracting([0xC0, 0xC1]))
  for scalar in scalarsOfEachByte {
    for key in ["\(scalar)", "1\(scalar)1"] {
      let id = ("a" as ID).extended(byKey: key)
      let kept = Div(id: id, hx: Hx(target: .id(id), preserve: true), children: [])
      let text = written(id)
      #expect(
        kept.render().html
          == "<div id=\"\(text)\" hx-target=\"#\(text)\" hx-preserve=\"true\"></div>")
      #expect(kept.check() == [])
      #expect(kept.render().refusals == [])
    }
  }
}

/// What a kit adds to a row's id is no other row's.
@Test func anIDAKitMakesOfARowsIsNoOtherRows() {
  let error = card.extended(byKey: "a").extended(by: "-error")
  #expect(error == "card-a-error")
  #expect(error != card.extended(byKey: "a-error"))
}

@Test func theIDBeforeAKeyIsRefusedAsBeforeASuffix() {
  let rule =
    #": an id is one token, not empty and without whitespace; write it as one word such as "email-field"; an id made of a row's key is ("row-" as ID).extended(byKey: key)"#
  func rows(_ base: ID) -> [String] {
    Div(
      children: ["a b", "c"].map {
        P(id: base.extended(byKey: $0, fileID: "Kit/Rows.swift", line: 3), children: [])
      }
    ).check().map(\.withValue)
  }
  #expect(rows("") == [#"Kit/Rows.swift:3: div > p#a_20b: ID """# + rule])
  let named = ("a b" as ID).named("Rows id", fileID: "Pages/Home.swift", line: 12)
  #expect(rows(named) == [#"Pages/Home.swift:12: div > p#a ba_20b: Rows id: ID "a b""# + rule])
  // The name stays for what an element alone refuses.
  let kept = Div(
    id: ("7-" as ID).named("Rows id", fileID: "Pages/Home.swift", line: 12).extended(byKey: "a b"),
    hx: Hx(preserve: true), children: [])
  let found = kept.check().map(\.withValue)
  #expect(found.count == 1)
  #expect(
    found.first?.hasPrefix(
      #"Pages/Home.swift:12: div#7-a_20b: Rows id: ID "7-a_20b" stands beside "#) == true,
    "\(found)")
}

@Test func theIDOfAKeyOfAMegabyteTakesATimeThatGrowsAsItDoes() {
  let growth = Growth(from: 1 << 15) {
    String(repeating: "a b-", count: $0 / 4)
  } walk: {
    _ = card.extended(byKey: $0)
  }
  #expect(growth.isLinear, "\(growth)")
}

/// htmx sends the id of a request's target in the header HX-Target. It is read here as README.md says that a test of a
/// server reads it: from the button's `hx-target` in the page.
@Test func aServerTellsTheRowOfARequestByTheTargetOfItsButton() {
  let albums = ["Side B", "Side_20B", "曲 7/1", "", "a"].map { Album(key: $0, title: "x") }
  let html = Ul(items: albums.map(albumRow)).render().html
  let rows = html.matches(of: /<li id="([^"]*)">x<button [^>]*hx-target="#([^"]*)"/)
  #expect(rows.count == albums.count)
  for (album, row) in zip(albums, rows) {
    let header = String(row.output.2)
    #expect(header == row.output.1, "the button names the row that it stands in")
    let told = albums.filter { albumOfTarget(header, in: [$0]) != nil }
    #expect(told.map(\.key) == [album.key])
  }
  #expect(albumOfTarget("album-b", in: albums) == nil)
}
