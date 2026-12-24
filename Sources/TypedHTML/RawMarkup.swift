internal import AttributeRules

/// What the page check reads of a `Raw`'s markup (decision 36).
struct RawMarkup {
  let ids: [ByteText]
  /// The `for` of each of its labels, which are taken to have words (decision 42).
  let labelledIDs: [ByteText]
  /// The typed elements after it may stand in a label it opens.
  let leavesALabelOpen: Bool
}

/// An approximation of parsing.html's tokenizer, enough for a start tag's id and a label's for (decision 36); a named
/// character reference beyond the five XML ones is kept as written.
func rawMarkup(_ html: String) -> RawMarkup {
  let bytes = Array(html.utf8)
  var ids: [ByteText] = []
  var labelledIDs: [ByteText] = []
  var openLabels = 0
  var position = 0
  var templateDepth = 0
  func at(_ offset: Int) -> UInt8? {
    position + offset < bytes.count ? bytes[position + offset] : nil
  }
  func starts(_ text: String, caseInsensitive: Bool = false) -> Bool {
    text.utf8.enumerated().allSatisfy { offset, byte in
      guard let found = at(offset) else { return false }
      return caseInsensitive ? asciiLowercased(found) == byte : found == byte
    }
  }
  func skip(past text: String, caseInsensitive: Bool = false) {
    while position < bytes.count && !starts(text, caseInsensitive: caseInsensitive) {
      position += 1
    }
    position = min(bytes.count, position + text.utf8.count)
  }
  func word(until stop: (UInt8) -> Bool) -> [UInt8] {
    let start = position
    while let byte = at(0), !stop(byte) { position += 1 }
    return Array(bytes[start..<position])
  }
  func endsTagName(_ byte: UInt8) -> Bool {
    isASCIIWhitespace(byte) || byte == UInt8(ascii: ">") || byte == UInt8(ascii: "/")
  }
  func skipSpace() {
    while let byte = at(0), isASCIIWhitespace(byte) { position += 1 }
  }
  while position < bytes.count {
    guard bytes[position] == UInt8(ascii: "<") else {
      position += 1
      continue
    }
    if starts("<!--") {
      position += 4
      // "<!-->" and "<!--->" end where they start (parsing.html, abrupt-closing-of-empty-comment).
      if starts(">") || starts("->") {
        skip(past: ">")
      } else {
        skip(past: "-->")
      }
    } else if starts("<![CDATA[") {
      skip(past: "]]>")
    } else if starts("<!") || starts("<?") {
      skip(past: ">")
    } else if starts("</") {
      position += 2
      let name = asciiLowercasedText(word(until: endsTagName))
      if name == "template" { templateDepth = max(0, templateDepth - 1) }
      if name == "label" && templateDepth == 0 { openLabels = max(0, openLabels - 1) }
      skip(past: ">")
    } else if let next = at(1), isASCIILetter(next) {
      position += 1
      let name = asciiLowercasedText(word(until: endsTagName))
      var id: String?
      var labelledID: String?
      while let byte = at(0), byte != UInt8(ascii: ">") {
        if isASCIIWhitespace(byte) || byte == UInt8(ascii: "/") {
          position += 1
          continue
        }
        // A name's first byte may be "=" (parsing.html, unexpected-equals-sign-before-attribute-name).
        let first = bytes[position]
        position += 1
        let attribute = asciiLowercasedText(
          [first] + word(until: { isASCIIWhitespace($0) || [0x2F, 0x3E, 0x3D].contains($0) }))
        skipSpace()
        var value: [UInt8] = []
        if at(0) == UInt8(ascii: "=") {
          position += 1
          skipSpace()
          if let quote = at(0), quote == UInt8(ascii: "\"") || quote == UInt8(ascii: "'") {
            position += 1
            value = word(until: { $0 == quote })
            position += 1
          } else {
            value = word(until: { isASCIIWhitespace($0) || $0 == UInt8(ascii: ">") })
          }
        }
        if id == nil && attribute == "id" {
          id = decodedCharacterReferences(value)
        }
        if labelledID == nil && attribute == "for" {
          labelledID = decodedCharacterReferences(value)
        }
      }
      position += 1
      if let id, !id.isEmpty, templateDepth == 0 {
        ids.append(ByteText(id))
      }
      if name == "label" && templateDepth == 0 {
        openLabels += 1
        if let labelledID { labelledIDs.append(ByteText(labelledID)) }
      }
      if name == "template" {
        templateDepth += 1
      } else if name == "plaintext" {
        position = bytes.count
      } else if rawTextElements.contains(name) {
        // "</textarea-end>" is the element's text (parsing.html, the RCDATA and RAWTEXT end tag name states).
        repeat {
          skip(past: "</" + name.text, caseInsensitive: true)
        } while at(0).map { !endsTagName($0) } ?? false
      }
    } else {
      position += 1
    }
  }
  return RawMarkup(ids: ids, labelledIDs: labelledIDs, leavesALabelOpen: openLabels > 0)
}

/// syntax.html's raw text and escapable raw text elements, and those whose text the parser reads as text.
private let rawTextElements: Set<ByteText> = [
  "script", "style", "textarea", "title", "iframe", "noembed", "noframes", "xmp",
]

private func asciiLowercasedText(_ bytes: [UInt8]) -> ByteText {
  ByteText(String(decoding: bytes.map(asciiLowercased), as: UTF8.self))
}

/// By UTF-8 byte, as "&", "#" and ";" are ASCII: parsing.html reads code points, so one that its neighbour joins to one
/// Character is one all the same, and the walk takes the length of the value, whatever it holds.
private func decodedCharacterReferences(_ value: [UInt8]) -> String {
  var out: [UInt8] = []
  out.reserveCapacity(value.count)
  var position = 0
  while position < value.count {
    let byte = value[position]
    position += 1
    guard byte == UInt8(ascii: "&") else {
      out.append(byte)
      continue
    }
    let reference = value[position...].prefix {
      $0 != UInt8(ascii: ";") && $0 != UInt8(ascii: "&")
    }
    let end = reference.endIndex
    if end < value.count, value[end] == UInt8(ascii: ";"), let text = referencedText(reference) {
      out += text.utf8
      position = end + 1
    } else {
      out.append(byte)
    }
  }
  return String(decoding: out, as: UTF8.self)
}

private let namedReferences: [(name: String, text: String)] = [
  ("amp", "&"), ("lt", "<"), ("gt", ">"), ("quot", "\""), ("apos", "'"),
]

/// What `reference`, the bytes between "&" and ";", stands for, or nil when it is no reference read here.
private func referencedText(_ reference: ArraySlice<UInt8>) -> String? {
  guard reference.first == UInt8(ascii: "#") else {
    return namedReferences.first { reference.elementsEqual($0.name.utf8) }?.text
  }
  let number = reference.dropFirst()
  let isHex = number.first.map(asciiLowercased) == UInt8(ascii: "x")
  let digits = isHex ? number.dropFirst() : number
  guard digits.allSatisfy({ isHex ? hexDigitValue($0) != nil : isASCIIDigit($0) }) else {
    return nil
  }
  return UInt32(String(decoding: digits, as: UTF8.self), radix: isHex ? 16 : 10)
    .flatMap(Unicode.Scalar.init).map { String($0) }
}
