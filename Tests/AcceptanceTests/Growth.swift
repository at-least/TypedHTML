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

private func threadProcessorTime() -> Duration {
  var time = timespec()
  unsafe clock_gettime(CLOCK_THREAD_CPUTIME_ID, &time)
  return .seconds(time.tv_sec) + .nanoseconds(time.tv_nsec)
}
