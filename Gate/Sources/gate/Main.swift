import OneGate
import TypedHTMLGate

/// What `gate` runs, from the repository's root.
@main struct Gate {
  static func main() {
    gateMain(
      on: [.linux, .macOS],
      test: TestCommand { _ in
        // two checkouts' runs would share the machine's cores
        try holdTheGateLock(named: "typedhtml")
        return [typedHTML]
      })
  }
}
