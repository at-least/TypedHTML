// The one reader of the lines of typedhtml-lint.txt and typedhtml-kit.txt. The plugin compiles this file too, through the
// link Plugins/TypedHTMLLint/ConfigLines.swift, as a plugin can import no library target and has to read a line as the
// tool does. So it uses the standard library alone, and nothing else of this module.

struct ConfigLine {
  /// Its place in the file, from 1.
  let number: Int
  /// The line's first word, such as `--exclude`.
  let option: String
  /// What follows it, without the space around it; empty where nothing does.
  let value: Substring
}

/// Each line that is not blank. `\r\n` ends one as `\n` does: Swift reads the two as one character, which is not `\n`.
func configLines(_ text: String) -> [ConfigLine] {
  text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated()
    .compactMap { index, line in
      let words = line.split(separator: " ", maxSplits: 1).map(trimmed)
      guard let option = words.first, !trimmed(line).isEmpty else { return nil }
      return ConfigLine(
        number: index + 1, option: String(option), value: words.count == 2 ? words[1] : "")
    }
}

/// What a `--stylesheet` line gives, `<target>: <path>[, built by <command>]`; `nil` where the path or the command it
/// announces is not there.
struct StylesheetLine {
  let target: String
  let path: String
  let command: String?

  init?(_ value: Substring) {
    guard let colon = value.firstIndex(of: ":") else { return nil }
    let given = value[value.index(after: colon)...]
    let mark = given.firstRange(of: ", built by")
    path = String(trimmed(given[..<(mark?.lowerBound ?? given.endIndex)]))
    command = mark.map { String(trimmed(given[$0.upperBound...])) }
    guard !path.isEmpty, command != "" else { return nil }
    target = String(trimmed(value[..<colon]))
  }
}

func trimmed(_ text: Substring) -> Substring {
  let start = text.firstIndex { !$0.isWhitespace } ?? text.endIndex
  let end = text.lastIndex { !$0.isWhitespace }.map(text.index(after:)) ?? start
  return text[start..<end]
}
