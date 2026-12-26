/// The parts open on the path, and which part is entered: one rule for the render and the check, so both stop at the
/// same one (decisions 31 and 53). Noncopyable, so what it gathers has one owner (decision 35).
struct OpenParts: ~Copyable {
  /// Outermost first, each with the elements open around it. No longer than the cap.
  private(set) var path: [(type: Any.Type, elements: Int)] = []
  /// The types held back, each with the place on `path` of its outermost open part, or `untilTheEnd`.
  private var held: [ObjectIdentifier: Int] = [:]
  /// How often each type was held back.
  private var holds: [ObjectIdentifier: Int] = [:]
  /// The types of which a part within the cap was left out, as the type was held back.
  private var leftOut: Set<ObjectIdentifier> = []

  enum Entrance {
    case entered
    /// Of a type held back or not: the refusal of the first part past the cap tells of it.
    case pastTheCap
    /// Within the cap, and left out as its type is held back: `isFirst` of its type, by which each type is told once.
    case heldBack(isFirst: Bool)
  }

  /// Not entered is a part past the cap, and one of a type held back: one that stood on a path past the cap more than
  /// once, until its outermost open part is left, and until the run ends the `holdLimit`th time.
  mutating func enter(_ type: Any.Type, elements: Int) -> Entrance {
    let isPastTheCap = elements + path.count + 1 > nestingLimit
    guard held[ObjectIdentifier(type)] == nil else {
      return isPastTheCap
        ? .pastTheCap : .heldBack(isFirst: leftOut.insert(ObjectIdentifier(type)).inserted)
    }
    path.append((type, elements))
    guard isPastTheCap else { return .entered }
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
    return .pastTheCap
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
