import TypedHTML

public struct Card: FlowPart {
  public init() {}

  public var content: [any Flow] {
    [P(children: ["card"])]
  }
}
