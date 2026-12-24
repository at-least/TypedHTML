extension Token {
  /// The literal text segments of a `.string` token, one per source line and split at interpolations, with Swift
  /// escapes decoded. Returns `[]` for non-string tokens.
  public func literalSegments() -> [(line: Int, text: String)] {
    pieces.flatMap { decoded($0, rawHashes: rawHashes).segments }
  }

  /// The decoded value of a single-line `.string` token with no interpolation and no escape Swift does not define,
  /// or `nil` otherwise: what the lint cannot read it lets pass (decision 36).
  func unescapedString() -> String? {
    // The pieces first: the text of a string that holds others is long, and is made when it is asked for.
    guard kind == .string, pieces.count == 1, literal?.holdsALineEnd == false else { return nil }
    let piece = decoded(pieces[0], rawHashes: rawHashes)
    return piece.hasUnknownEscape ? nil : piece.segments.map(\.text).joined()
  }
}

/// A piece's text, its escapes decoded, one segment per source line.
private func decoded(_ piece: LiteralPiece, rawHashes: Int) -> (
  segments: [(line: Int, text: String)], hasUnknownEscape: Bool
) {
  let scalars = Array(piece.text.unicodeScalars)
  var segments: [(line: Int, text: String)] = []
  var current: [Unicode.Scalar] = []
  var line = piece.line
  var hasUnknownEscape = false
  var at = 0

  func flush() {
    segments.append((line: line, text: String(String.UnicodeScalarView(current))))
    current.removeAll(keepingCapacity: true)
  }

  while at < scalars.count {
    let scalar = scalars[at]
    if let next = lineEnd(scalars, at: at) {
      flush()
      line += 1
      at = next
      continue
    }
    let after = at + 1 + rawHashes
    if scalar == "\\", matchesHashes(scalars, at: at + 1, count: rawHashes), after < scalars.count {
      let escape = decodeEscape(scalars, at: after, line: line)
      hasUnknownEscape = hasUnknownEscape || escape.unknown
      if let value = escape.scalar {
        current.append(value)
      } else if escape.line > line {
        flush()
      }
      line = escape.line
      at = escape.next
      continue
    }
    current.append(scalar)
    at += 1
  }
  flush()
  return (segments, hasUnknownEscape)
}

/// Where the next line starts, when the scalar at `index` ends one; the two of a "\r\n" end one together.
private func lineEnd(_ scalars: [Unicode.Scalar], at index: Int) -> Int? {
  guard scalars[index] == "\n" || scalars[index] == "\r" else { return nil }
  let isPair = scalars[index] == "\r" && index + 1 < scalars.count && scalars[index + 1] == "\n"
  return index + (isPair ? 2 : 1)
}

private func matchesHashes(_ scalars: [Unicode.Scalar], at start: Int, count: Int) -> Bool {
  guard start + count <= scalars.count else { return false }
  for offset in 0..<count where scalars[start + offset] != "#" {
    return false
  }
  return true
}

/// The escape after a `\` and its `#`s; an escape Swift does not define is `unknown`, its scalar kept as written.
private func decodeEscape(
  _ scalars: [Unicode.Scalar], at index: Int, line: Int
) -> (scalar: Unicode.Scalar?, next: Int, line: Int, unknown: Bool) {
  let simple: [Unicode.Scalar: Unicode.Scalar] = [
    "0": "\0", "\\": "\\", "t": "\t", "n": "\n", "r": "\r", "\"": "\"", "'": "'",
  ]
  if let value = simple[scalars[index]] { return (value, index + 1, line, false) }
  if let next = lineEnd(scalars, at: index) { return (nil, next, line + 1, false) }
  if scalars[index] == "u", index + 1 < scalars.count, scalars[index + 1] == "{" {
    var end = index + 2
    var value: UInt32 = 0
    var digits = 0
    while end < scalars.count, scalars[end] != "}", digits < 8,
      let digit = hexDigit(scalars[end])
    {
      value = (value << 4) | digit
      digits += 1
      end += 1
    }
    if digits > 0, end < scalars.count, scalars[end] == "}", let decoded = Unicode.Scalar(value) {
      return (decoded, end + 1, line, false)
    }
  }
  return (scalars[index], index + 1, line, true)
}

private func hexDigit(_ scalar: Unicode.Scalar) -> UInt32? {
  switch scalar.value {
  case 0x30...0x39: return scalar.value - 0x30
  case 0x41...0x46: return scalar.value - 0x41 + 10
  case 0x61...0x66: return scalar.value - 0x61 + 10
  default: return nil
  }
}
