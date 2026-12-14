extension Token {
  /// The literal text segments of a `.string` token, one per source line and split at interpolations, with Swift
  /// escapes decoded. Returns `[]` for non-string tokens.
  public func literalSegments() -> [(line: Int, text: String)] {
    guard kind == .string else { return [] }
    return parseStringLiteral(text, startingAt: line, rawHashes: rawHashes).segments
  }

  /// The decoded value of a single-line `.string` token with no interpolation and no escape Swift does not define,
  /// or `nil` otherwise: what the lint cannot read it lets pass (decision 36).
  func unescapedString() -> String? {
    guard kind == .string, !text.contains("\n") else { return nil }
    let parsed = parseStringLiteral(text, startingAt: line, rawHashes: rawHashes)
    guard !parsed.hasInterpolation, !parsed.hasUnknownEscape else { return nil }
    return parsed.segments.map(\.text).joined()
  }
}

private func parseStringLiteral(
  _ text: String, startingAt startLine: Int, rawHashes: Int
) -> (segments: [(line: Int, text: String)], hasInterpolation: Bool, hasUnknownEscape: Bool) {
  let scalars = Array(text.unicodeScalars)
  var segments: [(line: Int, text: String)] = []
  var current: [Unicode.Scalar] = []
  var line = startLine
  var hasInterpolation = false
  var hasUnknownEscape = false
  var at = 0

  func flush() {
    segments.append((line: line, text: String(String.UnicodeScalarView(current))))
    current.removeAll(keepingCapacity: true)
  }

  while at < scalars.count {
    let scalar = scalars[at]
    if scalar == "\n" {
      flush()
      line += 1
      at += 1
      continue
    }
    if scalar == "\\", matchesHashes(scalars, at: at + 1, count: rawHashes) {
      let after = at + 1 + rawHashes
      if after < scalars.count, scalars[after] == "(" {
        hasInterpolation = true
        flush()
        let skipped = skipInterpolation(scalars, from: after + 1, line: line)
        at = skipped.next
        line = skipped.line
        continue
      }
      if after < scalars.count {
        let decoded = decodeEscape(scalars, at: after, line: line)
        hasUnknownEscape = hasUnknownEscape || decoded.unknown
        if let value = decoded.scalar {
          current.append(value)
        } else if decoded.line > line {
          flush()
        }
        line = decoded.line
        at = decoded.next
        continue
      }
    }
    current.append(scalar)
    at += 1
  }
  flush()
  return (segments, hasInterpolation, hasUnknownEscape)
}

private func matchesHashes(_ scalars: [Unicode.Scalar], at start: Int, count: Int) -> Bool {
  guard start + count <= scalars.count else { return false }
  for offset in 0..<count where scalars[start + offset] != "#" {
    return false
  }
  return true
}

private func skipInterpolation(
  _ scalars: [Unicode.Scalar], from start: Int, line startLine: Int
) -> (next: Int, line: Int) {
  var at = start
  var line = startLine
  var depth = 1
  while at < scalars.count && depth > 0 {
    switch scalars[at] {
    case "\n":
      line += 1
      at += 1
    case "\"":
      let skipped = skipNestedString(scalars, from: at + 1, line: line)
      at = skipped.next
      line = skipped.line
    case "(":
      depth += 1
      at += 1
    case ")":
      depth -= 1
      at += 1
    default:
      at += 1
    }
  }
  return (at, line)
}

private func skipNestedString(
  _ scalars: [Unicode.Scalar], from start: Int, line startLine: Int
) -> (next: Int, line: Int) {
  var at = start
  var line = startLine
  while at < scalars.count {
    let scalar = scalars[at]
    if scalar == "\n" {
      line += 1
      at += 1
      continue
    }
    if scalar == "\\" {
      if at + 1 < scalars.count, scalars[at + 1] == "\n" { line += 1 }
      at += 2
      continue
    }
    if scalar == "\"" {
      return (at + 1, line)
    }
    at += 1
  }
  return (at, line)
}

/// The escape after a `\` and its `#`s; an escape Swift does not define is `unknown`, its scalar kept as written.
private func decodeEscape(
  _ scalars: [Unicode.Scalar], at index: Int, line: Int
) -> (scalar: Unicode.Scalar?, next: Int, line: Int, unknown: Bool) {
  let simple: [Unicode.Scalar: Unicode.Scalar] = [
    "0": "\0", "\\": "\\", "t": "\t", "n": "\n", "r": "\r", "\"": "\"", "'": "'",
  ]
  if let value = simple[scalars[index]] { return (value, index + 1, line, false) }
  if scalars[index] == "\n" { return (nil, index + 1, line + 1, false) }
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
