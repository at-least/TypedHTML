import Foundation

/// How a walk's time grows from a length to one of 32 times as much, as the processor time of the thread that walks:
/// another program's load takes the processor from the thread and adds only what it does to the caches they share. A
/// time is the least of several, and the two lengths are walked in turn, so that what slows a stretch of the test slows
/// both. `short` is a length at which the walk to be refused spends its time on what grows as the square, and not on
/// the rest: the one put back once tells it.
struct Growth: CustomStringConvertible {
  static let factor = 32
  /// Between a time that grows as the length does, 32 times, and one that grows as its square, 1,024 times. The thread
  /// may walk one length on a slow kind of core and the other on a fast one, so the bound stands more than four times
  /// from what each was measured to take: 23 to 33 times, and 707 to 862 with a square put back.
  static let linearBound = 160.0
  static let samples = 3

  let short: Int
  let shortTime: Duration
  let longTime: Duration

  /// `input` is made for each length outside the time measured. The first walk, whose time holds what is made once in
  /// a process, is not measured.
  init<Input>(from short: Int, of input: (_ length: Int) -> Input, walk: (Input) -> Void) {
    let (shortInput, longInput) = (input(short), input(short * Growth.factor))
    walk(shortInput)
    let times = (0..<Growth.samples).map { _ in
      (short: processorTime { walk(shortInput) }, long: processorTime { walk(longInput) })
    }
    self.short = short
    shortTime = times.map(\.short).min() ?? .zero
    longTime = times.map(\.long).min() ?? .zero
  }

  var isLinear: Bool { longTime / shortTime < Growth.linearBound }

  var description: String {
    "\(shortTime) for a length of \(short) and \(longTime) for \(short * Growth.factor), \(longTime / shortTime) times as long, where a walk that grows as the length does takes \(Growth.factor) times and fewer than \(Growth.linearBound) are allowed"
  }
}

private func processorTime(of walk: () -> Void) -> Duration {
  let start = threadProcessorTime()
  walk()
  return threadProcessorTime() - start
}

/// The clock is lent two `Int`s as the `timespec` it writes: on every 64-bit system the package is tested on, a
/// `timespec` is the seconds and then the nanoseconds, an `Int` each. Its `init()` and its members are not used, as
/// MemberImportVisibility (decision 54) refuses each under Swift 6.4.3 on Linux: "property 'tv_sec' is not available due
/// to missing import of defining module 'SwiftOverlayShims'", a module that no source is to import. A build from
/// nothing, with no .build, shows it; one on top of an earlier build, a failed one too, may take them.
private func threadProcessorTime() -> Duration {
  var time = (seconds: 0, nanoseconds: 0)
  guard MemoryLayout<timespec>.size == MemoryLayout.size(ofValue: time) else {
    fatalError(
      "a timespec is \(MemoryLayout<timespec>.size) bytes here, not two Ints: read the clock by its layout on this system"
    )
  }
  let status = withUnsafeMutablePointer(to: &time) {
    unsafe $0.withMemoryRebound(to: timespec.self, capacity: 1) {
      unsafe clock_gettime(CLOCK_THREAD_CPUTIME_ID, $0)
    }
  }
  guard status == 0 else {
    fatalError(
      "clock_gettime gave \(status), not 0, for the thread's processor time: errno \(errno)")
  }
  return .seconds(time.seconds) + .nanoseconds(time.nanoseconds)
}
