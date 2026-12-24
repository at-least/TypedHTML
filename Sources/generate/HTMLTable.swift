import Foundation

struct Cell {
  let html: String

  var text: String {
    var result = ""
    var inTag = false
    for character in html {
      switch character {
      case "<": inTag = true
      case ">": inTag = false
      default: if !inTag { result.append(character) }
      }
    }
    let decoded =
      result
      .replacingOccurrences(of: "&lt;", with: "<")
      .replacingOccurrences(of: "&gt;", with: ">")
      .replacingOccurrences(of: "&quot;", with: "\"")
      .replacingOccurrences(of: "&amp;", with: "&")
    return decoded.split(whereSeparator: \.isWhitespace).joined(separator: " ")
  }

  var codes: [String] {
    html.components(separatedBy: "<code").dropFirst().compactMap { piece in
      guard let end = piece.range(of: "</code>") else { return nil }
      return Cell(html: "<code" + piece[..<end.lowerBound]).text
    }
  }

  var items: [String] {
    text.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter {
      !$0.isEmpty
    }
  }
}

struct SpecError: Error, CustomStringConvertible {
  let description: String
}

func tableRows(captioned caption: String, in page: String) throws -> [[Cell]] {
  guard let start = page.range(of: "<caption>" + caption) else {
    throw SpecError(description: "spec: no table captioned \"\(caption)\"")
  }
  return try bodyRows(of: page[start.upperBound...], named: caption)
}

/// The rows of the first table of `text`; `name` is what a refusal calls it.
func bodyRows(of text: Substring, named name: String) throws -> [[Cell]] {
  guard let end = text.range(of: "</table>") else {
    throw SpecError(description: "spec: no table of \"\(name)\"")
  }
  let table = text[..<end.lowerBound]
  guard let body = table.range(of: "<tbody>") else {
    throw SpecError(description: "spec: table \"\(name)\" has no tbody")
  }
  return table[body.upperBound...].components(separatedBy: "<tr>").dropFirst().map { row in
    row.split(separator: /<t[dh](?: [^>]*)?>/, omittingEmptySubsequences: false).dropFirst()
      .map { Cell(html: String($0)) }
  }
}
