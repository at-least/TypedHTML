import Foundation
import SourceRules
import Testing

private let packageRoot = URL(filePath: #filePath)
  .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

/// The strings of a source, but the messages of its `@available`, each as the text between its interpolations and the
/// line it stands on.
private func strings(of path: String) throws -> [(line: Int, pieces: [String])] {
  let source = try String(contentsOf: packageRoot.appending(path: path), encoding: .utf8)
  let tokens = lex(source)
  return tokens.indices.compactMap { index in
    guard tokens[index].kind == .string, index < 2 || tokens[index - 2].code != "message" else {
      return nil
    }
    return (tokens[index].line, tokens[index].literalSegments().map(\.text))
  }
}

/// The pieces one after another, whatever stands between two.
private func pattern(_ pieces: [String]) -> String {
  pieces.map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: ".*")
}

private func matches(_ text: String, _ pattern: String) -> Bool {
  text.range(of: pattern, options: .regularExpression) != nil
}

private let page = "Tests/AcceptanceTests/RefusedPageTests.swift"
private let table = "heldElsewhere in Tests/SourceRulesTests/RefusalWordingTests.swift"

/// The rule and the fix of each line of a list of the page's file. `place`: how many parts stand before the rule.
private func refusals(in list: String, place: Int) throws -> [(rule: String, fix: String?)] {
  let source = try String(contentsOf: packageRoot.appending(path: page), encoding: .utf8)
  let tokens = lex(source)
  let start = try #require(
    tokens.indices.dropFirst().first {
      tokens[$0].code == list && tokens[$0 - 1].code == "let"
    }, "\(page) declares no list \(list)")
  return try tokens[start...].prefix { $0.code != "]" }.filter { $0.kind == .string }.map { line in
    let parts = line.literalSegments().map(\.text).joined().components(separatedBy: " | ")
    try #require(parts.count > place, "\(page):\(line.line): a line of \(list) with no rule")
    return (parts[place], parts.count > place + 1 ? parts[place + 1] : nil)
  }
}

/// The wordings that no line of the page's begins or ends with, an interpolation written as "…", each with the test that
/// holds it.
private let heldElsewhere: [String: (file: String, test: String)] = [
  // A page hidden whole has no name judged, so no other refusal of a name would be reached beside it.
  "drop it: the whole page would be hidden": (
    "Tests/AcceptanceTests/PageCheckTests.swift", "ariaHiddenOnTheBodyIsRefused"
  ),
  // The check tells of the first part past the cap alone, which on the page is one that contains itself.
  "… contain each other; give one's content a case that holds none of them": (
    "Tests/AcceptanceTests/StackTests.swift", "twoPartsThatContainEachOtherAreRefusedNamingBoth"
  ),
  // A part below as many elements as a page takes: the check tells of the first part past the cap alone here too.
  "a page nests tens of elements: build the deep levels as a list of siblings": (
    page, "aPartBelowAsManyElementsAsThePageTakesIsRefusedWithAListAsTheFix"
  ),
  // The page's part that contains itself holds itself once, so none of it is left out below the cap.
  "parts of this type no deeper than … elements and parts are left out too, as the type is repeated on a path nested deeper":
    (
      "Tests/AcceptanceTests/EndlessPartTests.swift", "aPartThatHoldsItselfTwiceEndsWithTwoRefusals"
    ),
  "mend that path as its own refusal says, and give the part that lays out the page and the one in each level of the data types of their own":
    (
      "Tests/AcceptanceTests/EndlessPartTests.swift", "aPartThatHoldsItselfTwiceEndsWithTwoRefusals"
    ),
  // The page's selectors start with words that a case says, in no trigger and in no swap.
  "…, which no case of HxSelector says: leave it out, and name an element of the page": (
    "Tests/AcceptanceTests/HxTests.swift", "aCSSSelectorStartingWithAnHtmxKeywordIsRefused"
  ),
  ": write from: .document": (
    "Tests/AcceptanceTests/HxTests.swift", "aTriggersSourceStartingWithAnHtmxKeywordIsRefused"
  ),
  ": write from: .window": (
    "Tests/AcceptanceTests/HxTests.swift", "aTriggersSourceStartingWithAnHtmxKeywordIsRefused"
  ),
  "leave from: out, as a trigger listens on its own element": (
    "Tests/AcceptanceTests/HxTests.swift", "aTriggersSourceStartingWithAnHtmxKeywordIsRefused"
  ),
  "HxTrigger from: .this is to htmx an element named this, and the trigger never fires: …": (
    "Tests/AcceptanceTests/HxTests.swift", "aTriggerFromThisIsRefusedAndLeftOut"
  ),
  ": use .windowTop or .windowBottom": (
    "Tests/AcceptanceTests/HxTests.swift", "aSelectorOfASwapStartingWithAnHtmxKeywordIsRefused"
  ),
  ", and scroll: moves no window: leave scroll: out, and write show: .windowTop or show: .windowBottom":
    (
      "Tests/AcceptanceTests/HxTests.swift", "aSelectorOfASwapStartingWithAnHtmxKeywordIsRefused"
    ),
  ", which is no CSS: give the CSS of the element itself, such as a class or \"main>form\"":
    (
      "Tests/AcceptanceTests/HxTests.swift", "aSelectorOfASwapStartingWithAnHtmxKeywordIsRefused"
    ),
  // No element of the page is swapped by an attribute of `attributes:`.
  " holds a comma, at which htmx splits what it finds the element of hx-swap-oob by, or whitespace, which it takes off its end: name the element in the attribute's value after the style, with CSS's escape, as in …":
    (
      "Tests/AcceptanceTests/HxTests.swift",
      "anOutOfBandSwapInAttributesByAnIDThatHtmxWouldSplitIsRefused"
    ),
  "value: #\"…:#a\\00002cb\"# for … and the id \"a,b\"": (
    "Tests/AcceptanceTests/HxTests.swift",
    "theFixOfAnOutOfBandSwapInAttributesKeepsTheStyle"
  ),
  // The page's hx-sync is refused for its colon.
  " is to htmx an element named unset beside a strategy or a space, and where it finds none it sends no request: write HxSync(.css(\"unset\")), with no strategy, to drop an ancestor's hx-sync, or name the element whose requests this one waits for":
    (
      "Tests/AcceptanceTests/HxRefusedSelectorTests.swift",
      "aSyncOfUnsetThatIsNotTheWholeAttributeIsRefused"
    ),
  // The page's swap by a selector names one id.
  "Hx swapOOB: .bySelector's selector": (
    "Tests/AcceptanceTests/HxSelectorListTests.swift",
    "aMarkInAStringThatEndsHtmxsBeforeACommaIsRefusedWhereverItStands"
  ),
  // The page's swaps have no selector with a mark in a string.
  "#\"[title='a\\00003cb']\"# for the title \"a<b\" and #\"[title='a\\00002f>b']\"# for the title \"a/>b\"":
    (
      "Tests/AcceptanceTests/HxSelectorListTests.swift",
      "aMarkInAStringThatEndsHtmxsBeforeACommaIsRefusedWhereverItStands"
    ),
  // Two swaps of one id in a reply: the page is a document, in which no swap is read.
  " is swapped again in one reply, and this swap takes out all that the swap at … left in the element":
    (
      "Tests/AcceptanceTests/ReplySwapTests.swift", "eachPairOfSwapsOfOneIDIsJudgedAsHtmxRunsIt"
    ),
  "swap the element once, with all that it is to hold, or let the one that adds to it, as .byID(.beforeend), run last: htmx runs those in a template after those beside it":
    (
      "Tests/AcceptanceTests/ReplySwapTests.swift", "eachPairOfSwapsOfOneIDIsJudgedAsHtmxRunsIt"
    ),
  " is swapped in one reply after the swap at … deleted the element, so htmx finds none": (
    "Tests/AcceptanceTests/ReplySwapTests.swift", "eachPairOfSwapsOfOneIDIsJudgedAsHtmxRunsIt"
  ),
  "leave one of the two out: .replace alone puts a new element in its place": (
    "Tests/AcceptanceTests/ReplySwapTests.swift", "eachPairOfSwapsOfOneIDIsJudgedAsHtmxRunsIt"
  ),
  // What a rule says in its middle.
  "a href": (page, "aPageHoldingEveryRefusalIsWrittenAndChecked"),
  "subtitles or captions": (page, "aPageHoldingEveryRefusalIsWrittenAndChecked"),
  "with no type:, which is .text": (
    "Tests/AcceptanceTests/AutocompleteTests.swift",
    "aFieldInappropriateForAnInputsTypeIsRefusedNamingTheTypesThatTakeIt"
  ),
  " (type: .text with inputmode: .numeric keeps the keypad)": (
    "Tests/AcceptanceTests/AutocompleteTests.swift",
    "aFieldInappropriateForAnInputsTypeIsRefusedNamingTheTypesThatTakeIt"
  ),
  " (type: .text with inputmode: .tel keeps the keypad)": (
    "Tests/AcceptanceTests/AutocompleteTests.swift",
    "aFieldInappropriateForAnInputsTypeIsRefusedNamingTheTypesThatTakeIt"
  ),
  ", or give .field(.addressLine1) in an Input of type .text, for the first line alone": (
    "Tests/AcceptanceTests/AutocompleteTests.swift",
    "aFieldInappropriateForAnInputsTypeIsRefusedNamingTheTypesThatTakeIt"
  ),
  ", a Textarea or a Select": (
    "Tests/AcceptanceTests/AutocompleteTests.swift",
    "aFieldInappropriateForAnInputsTypeIsRefusedNamingTheTypesThatTakeIt"
  ),
  " or a Select": (
    "Tests/AcceptanceTests/AutocompleteTests.swift",
    "aFieldInappropriateForAnInputsTypeIsRefusedNamingTheTypesThatTakeIt"
  ),
  ", or a Textarea": (
    "Tests/AcceptanceTests/AutocompleteTests.swift", "aRefusedFieldWithWebauthnIsNotSentToASelect"
  ),
  // htmx's words, of no refusal.
  "queue first": (
    "Tests/SourceRulesTests/CaseWordsTests.swift", "theWordsOfHxSyncStrategyAreHtmxs"
  ),
  "queue last": (
    "Tests/SourceRulesTests/CaseWordsTests.swift", "theWordsOfHxSyncStrategyAreHtmxs"
  ),
  "queue all": (
    "Tests/SourceRulesTests/CaseWordsTests.swift", "theWordsOfHxSyncStrategyAreHtmxs"
  ),
]

/// The page reaches each refusal worded in Sources/TypedHTML, or `heldElsewhere` names the test that does. A string there
/// is taken for such a wording when it has two words or more, in a generated file three, and is reached when it is the whole
/// fix of a line of the page's, or begins or ends a line's rule. So these are passed over: a wording of one word (the
/// `.this` and `.find` of Hx.swift's fixes); an element and its parameter in a generated file ("Circle cx"); and one that
/// differs from another in its interpolations alone, or is the beginning or the end of another's rule.
@Test func eachWordingOfARefusalIsReachedByThePageOrByATestNamedForIt() throws {
  let reached = try refusals(in: "wanted", place: 2) + refusals(in: "wantedInLog", place: 1)
  let folder = "Sources/TypedHTML"
  var read = 0
  var unreached: Set<String> = []
  for file in try FileManager.default.subpathsOfDirectory(
    atPath: packageRoot.appending(path: folder).path
  ).sorted() where file.hasSuffix(".swift") {
    let least = file.hasSuffix(".generated.swift") ? 3 : 2
    for (line, pieces) in try strings(of: "\(folder)/\(file)") {
      let wording = pieces.joined(separator: "…")
      guard wording.split(separator: " ").count >= least, wording.contains(where: \.isLetter)
      else { continue }
      read += 1
      let words = pattern(pieces)
      let isReached = reached.contains { rule, fix in
        matches(rule, "^\(words)|\(words)$") || fix.map { matches($0, "^\(words)$") } == true
      }
      guard !isReached else { continue }
      unreached.insert(wording)
      if heldElsewhere[wording] == nil {
        Issue.record(
          """
          \(folder)/\(file):\(line): no line of \(page) is worded "\(wording)".
            Where a refusal had other words before: write the new ones in its line of wanted there, or in its row of \(table).
            Where the refusal is new: give that page what is refused so, and wanted its line; where the page cannot hold it beside the rest, write a test that compares the whole refusal and name it in \(table).
            Where the string is no refusal's: name it in \(table), with the test that holds what it writes.
          """)
      }
    }
  }
  #expect(read > 50, "the wordings are not read")
  for (wording, held) in heldElsewhere {
    #expect(
      unreached.contains(wording),
      "\(folder) has no string \"\(wording)\", or a line of \(page) is worded so: where it has other words now, write them in its row of \(table), else delete the row"
    )
    let source = try String(contentsOf: packageRoot.appending(path: held.file), encoding: .utf8)
    #expect(
      source.contains("func \(held.test)("),
      "\(held.file) has no test \(held.test): name in heldElsewhere the test that holds \"\(wording)\" now"
    )
    #expect(
      try strings(of: held.file).contains {
        matches($0.pieces.joined(), pattern(wording.components(separatedBy: "…")))
      },
      "\(held.file) has no text \"\(wording)\": name in heldElsewhere the test that holds it now")
  }
}
