/// The parts open on the path, and which part is entered: one rule for the render and the check, so both stop at the
/// same one (decisions 31 and 53). Noncopyable, so what it gathers has one owner (decision 35).
struct OpenParts: ~Copyable {
  /// Outermost first, each with the elements open around it. No longer than the cap.
  private(set) var path: [(type: Any.Type, elements: Int)] = []
  /// The types held back, each with the place on `path` of its outermost open part, or `untilTheEnd`.
  private var held: [ObjectIdentifier: Int] = [:]
  /// How often each type was held back.
  private var holds: [ObjectIdentifier: Int] = [:]

  /// False for a part past the cap, and for one of a type held back: one that stood on a path past the cap more than
  /// once, until its outermost open part is left, and until the run ends the `holdLimit`th time.
  mutating func enter(_ type: Any.Type, elements: Int) -> Bool {
    guard held[ObjectIdentifier(type)] == nil else { return false }
    path.append((type, elements))
    guard elements + path.count > nestingLimit else { return true }
    var outermost: [ObjectIdentifier: Int] = [:]
    for (place, part) in path.enumerated() {
      let id = ObjectIdentifier(part.type)
      if let first = outermost[id] {
        // One held already keeps its place, `untilTheEnd` too.
        if held[id] == nil {
          let times = holds[id, default: 0] + 1
          holds[id] = times
          held[id] = times < holdLimit ? first : untilTheEnd
        }
      } else {
        outermost[id] = place
      }
    }
    path.removeLast()
    return false
  }

  mutating func leave() {
    path.removeLast()
    for (id, place) in held where place == path.count {
      held[id] = nil
    }
  }
}

/// Decision 53: the time a type is held back that lasts until the run ends, so it is let go once less. A page has a few
/// trees too deep, each with what follows it whole; the cycles of a run have a bound.
private let holdLimit = 16

/// No place on a path.
private let untilTheEnd = -1
