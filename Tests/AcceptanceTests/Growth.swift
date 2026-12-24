import Foundation
import Testing

/// How a walk's time grows from a text of one length to one of 8 times the length, as the processor time of the thread
/// that walks: another program's load takes the processor from the thread and adds nothing to it, and a faster machine
/// makes both times shorter. `short` is a length at which the walk to be refused spends its time on what grows as the
/// square, and not on the rest: the one put back once tells it.
struct Growth: CustomStringConvertible {
  static let factor = 8
  /// Between a time that grows as the text does, 8 times, and one that grows as its square, 64 times.
  static let linearBound = 22.0

  let short: Int
  let shortTime: Duration
  let longTime: Duration

  /// `text` is made for each length outside the time measured.
  init(from short: Int, of text: (_ bytes: Int) -> String, walk: (String) -> Void) {
    self.short = short
    shortTime = processorTime(of: walk, text(short))
    longTime = processorTime(of: walk, text(short * Growth.factor))
  }

  var isLinear: Bool { longTime / shortTime < Growth.linearBound }

  var description: String {
    "\(shortTime) for \(short) bytes and \(longTime) for \(short * Growth.factor), \(longTime / shortTime) times as long, where a walk that grows as the text does takes \(Growth.factor) times and fewer than \(Growth.linearBound) are allowed"
  }
}

private func processorTime(of walk: (String) -> Void, _ text: String) -> Duration {
  let start = threadProcessorTime()
  walk(text)
  return threadProcessorTime() - start
}

private func threadProcessorTime() -> Duration {
  var time = timespec()
  unsafe clock_gettime(CLOCK_THREAD_CPUTIME_ID, &time)
  return .seconds(time.tv_sec) + .nanoseconds(time.tv_nsec)
}
