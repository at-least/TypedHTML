/// The parts open on the path, and which part is entered: one rule for the render and the check, so both stop at the
/// same one (decisions 31 and 53). Noncopyable, so what it gathers has one owner (decision 35).
struct OpenParts: ~Copyable {
  /// Outermost first, each with the elements open around it. No longer than the cap.
  private(set) var path: [(type: Any.Type, elements: Int)] = []
  /// The types that stood on a path past the cap more than once, each with the place on `path` of its outermost part.
  private var repeated: [ObjectIdentifier: Int] = [:]

  /// False for a part past the cap, and, once a path has passed it, for one of a type that stood there more than once,
  /// until the outermost part of that type is left: a part that holds itself twice has some 2^128 below it.
  mutating func enter(_ type: Any.Type, elements: Int) -> Bool {
    guard repeated[ObjectIdentifier(type)] == nil else { return false }
    path.append((type, elements))
    guard elements + path.count > nestingLimit else { return true }
    var outermost: [ObjectIdentifier: Int] = [:]
    for (place, part) in path.enumerated() {
      let id = ObjectIdentifier(part.type)
      if let first = outermost[id] {
        repeated[id] = first
      } else {
        outermost[id] = place
      }
    }
    path.removeLast()
    return false
  }

  mutating func leave() {
    path.removeLast()
    if !repeated.isEmpty {
      repeated = repeated.filter { $0.value < path.count }
    }
  }
}
