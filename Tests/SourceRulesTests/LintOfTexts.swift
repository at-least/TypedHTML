import SourceRules

/// `lint` over texts the test holds, by the paths it gives them.
func lint(
  _ files: [(path: String, text: String)], partSources: [(path: String, text: String)],
  printsCounts: Bool, target: LintTarget?
) -> LintResult {
  let texts = Dictionary(uniqueKeysWithValues: (files + partSources).map { ($0.path, $0.text) })
  return lint(
    files.map(\.path), partSources: partSources.map(\.path), printsCounts: printsCounts,
    target: target
  ) { texts[$0] ?? "" }
}

extension ClassReader {
  init(_ files: [[Token]], declared: Set<String>) {
    var places = ClassPlaces()
    for file in files { places.add(file) }
    self.init(places, declared: declared)
  }
}
