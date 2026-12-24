internal import AttributeRules

/// The classes a stylesheet's selectors name, each unescaped (`hover\:mt-4` is hover:mt-4), from any CSS: Tailwind's
/// built file, a kit's, one written by hand. `.group` in `:is(:where(.group):hover *)` counts, so a mark is defined
/// while a utility reads it.
package func stylesheetClasses(_ css: String) -> Set<String> {
  let bytes = Array(css.utf8)
  var found: Set<String> = []
  var preludeStart = 0
  var skippedDepth: Int?
  var depth = 0
  var at = 0
  func skipString(_ start: Int) -> Int {
    var at = start + 1
    while at < bytes.count, bytes[at] != bytes[start] { at += bytes[at] == 0x5C ? 2 : 1 }
    return min(at + 1, bytes.count)
  }
  while at < bytes.count {
    switch bytes[at] {
    case UInt8(ascii: "/") where at + 1 < bytes.count && bytes[at + 1] == UInt8(ascii: "*"):
      at = commentEnd(at, in: bytes)
      if bytes[preludeStart..<at].first(where: { $0 > 0x20 }) == UInt8(ascii: "/") {
        preludeStart = at
      }
      continue
    case UInt8(ascii: "\""), UInt8(ascii: "'"):
      at = skipString(at)
      continue
    case let byte where byte == 0x5C || isNameByte(byte):
      at = afterName(at, in: bytes)
      continue
    case UInt8(ascii: ";"):
      preludeStart = at + 1
    case UInt8(ascii: "{"):
      let prelude = Array(bytes[preludeStart..<at])
      let text = prelude.drop { $0 <= 0x20 }
      depth += 1
      if skippedDepth == nil {
        if text.first == UInt8(ascii: "@") {
          // At-rule names ignore case.
          let name = String(decoding: text.prefix { $0 > 0x20 && $0 != 0x28 }, as: UTF8.self)
            .lowercased()
          if name == "@scope" {
            selectorClasses(prelude, into: &found)
          } else if !["@media", "@supports", "@layer", "@container", "@starting-style"]
            .contains(name)
          {
            skippedDepth = depth
          }
        } else {
          selectorClasses(prelude, into: &found)
        }
      }
      preludeStart = at + 1
    case UInt8(ascii: "}"):
      if skippedDepth == depth { skippedDepth = nil }
      depth -= 1
      preludeStart = at + 1
    default: break
    }
    at += 1
  }
  return found
}

/// Of a name but its escapes, whose "\\" and what follows it are read together.
private func isNameByte(_ byte: UInt8) -> Bool {
  isASCIIAlphanumeric(byte) || byte == 0x2D || byte == 0x5F || byte >= 0x80
}

/// The end of the name at `start`, and of the whole of css-syntax's url token where it is `url(` with no quote after it:
/// no comment and no string begins in one, so `url(//cdn.example/*.png)` ends at its ")".
private func afterName(_ start: Int, in bytes: [UInt8]) -> Int {
  var at = start
  while at < bytes.count, bytes[at] == 0x5C || isNameByte(bytes[at]) {
    at += bytes[at] == 0x5C ? 2 : 1
  }
  guard at < bytes.count, bytes[at] == UInt8(ascii: "("),
    bytes[start..<at].map(asciiLowercased) == Array("url".utf8)
  else { return min(at, bytes.count) }
  var end = at + 1
  while end < bytes.count, isASCIIWhitespace(bytes[end]) { end += 1 }
  if end < bytes.count, bytes[end] == 0x22 || bytes[end] == 0x27 { return end }
  while end < bytes.count, bytes[end] != UInt8(ascii: ")") { end += bytes[end] == 0x5C ? 2 : 1 }
  return min(end + 1, bytes.count)
}

private func commentEnd(_ start: Int, in bytes: [UInt8]) -> Int {
  var at = start + 2
  while at + 1 < bytes.count, !(bytes[at] == 0x2A && bytes[at + 1] == 0x2F) { at += 1 }
  return min(at + 2, bytes.count)
}

private func selectorClasses(_ bytes: [UInt8], into found: inout Set<String>) {
  var at = 0
  while at < bytes.count {
    switch bytes[at] {
    case UInt8(ascii: "/") where at + 1 < bytes.count && bytes[at + 1] == UInt8(ascii: "*"):
      at = commentEnd(at, in: bytes)
    case 0x5C: at += 2
    case UInt8(ascii: "["):
      while at < bytes.count, bytes[at] != UInt8(ascii: "]") {
        if bytes[at] == 0x22 || bytes[at] == 0x27 {
          let quote = bytes[at]
          at += 1
          while at < bytes.count, bytes[at] != quote { at += bytes[at] == 0x5C ? 2 : 1 }
        }
        at += 1
      }
    case UInt8(ascii: "."):
      at += 1
      var name: [UInt8] = []
      while at < bytes.count {
        let byte = bytes[at]
        if byte == 0x5C, at + 1 < bytes.count {
          at += 1
          var digits = 0
          var value: UInt32 = 0
          while digits < 6, at < bytes.count,
            let digit = Character(UnicodeScalar(bytes[at])).hexDigitValue
          {
            value = value * 16 + UInt32(digit)
            digits += 1
            at += 1
          }
          if digits == 0 {
            name.append(bytes[at])
            at += 1
          } else {
            name += Array(String(Character(UnicodeScalar(value) ?? "\u{FFFD}")).utf8)
            if at < bytes.count, bytes[at] <= 0x20 { at += 1 }
          }
        } else if isNameByte(byte) {
          name.append(byte)
          at += 1
        } else {
          break
        }
      }
      if !name.isEmpty { found.insert(String(decoding: name, as: UTF8.self)) }
    default: at += 1
    }
  }
}

/// The class spelled nearest, when it is near enough to be what was meant.
package func nearestClass(to name: String, in classes: Set<String>) -> String? {
  let target = Array(name.utf8)
  var limit = max(1, target.count / 4)
  var nearest: String?
  for candidate in classes where abs(candidate.utf8.count - target.count) <= limit {
    guard let distance = editDistance(target, Array(candidate.utf8), limit: limit) else { continue }
    if distance < limit || nearest.map({ candidate < $0 }) ?? true {
      (limit, nearest) = (distance, candidate)
    }
  }
  return nearest
}

/// The letters to add, drop or change to make one the other, or `nil` past the limit.
private func editDistance(_ left: [UInt8], _ right: [UInt8], limit: Int) -> Int? {
  var row = Array(0...right.count)
  for (i, l) in left.enumerated() {
    var diagonal = row[0]
    row[0] = i + 1
    for (j, r) in right.enumerated() {
      let next = min(row[j] + 1, row[j + 1] + 1, diagonal + (l == r ? 0 : 1))
      diagonal = row[j + 1]
      row[j + 1] = next
    }
    // No later row is below the least of this one.
    if row.allSatisfy({ $0 > limit }) { return nil }
  }
  return row[right.count] <= limit ? row[right.count] : nil
}
