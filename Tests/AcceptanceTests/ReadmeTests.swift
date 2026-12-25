import Foundation
import Testing
import TypedHTML

@Test func readmesExampleIsReadmeExampleSwift() throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().path
  let readme = try String(contentsOfFile: root + "/README.md", encoding: .utf8)
  let example = try String(
    contentsOfFile: root + "/Tests/AcceptanceTests/ReadmeExample.swift", encoding: .utf8)
  let block = readme.components(separatedBy: "```swift\n").dropFirst().first?.components(
    separatedBy: "```"
  ).first
  #expect(block == example)
}

@Test func readmesPartThatNestsByDataIsReadmeRepliesSwift() throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().path
  let readme = try String(contentsOfFile: root + "/README.md", encoding: .utf8)
  let replies = try String(
    contentsOfFile: root + "/Tests/AcceptanceTests/ReadmeReplies.swift", encoding: .utf8)
  #expect(readme.contains("```swift\n\(replies)```\n"))
}

@Test func readmesConstantWordsAreReadmeWordsSwift() throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().path
  let readme = try String(contentsOfFile: root + "/README.md", encoding: .utf8)
  let words = try String(
    contentsOfFile: root + "/Tests/AcceptanceTests/ReadmeWords.swift", encoding: .utf8)
  #expect(readme.contains("```swift\n\(words)```\n"))
  #expect(
    copyButton(for: "Jobs").render().html
      == #"<button type="button" aria-label="Copy link to Jobs">Copy link</button>"#)
}

@Test func readmesRowsAreReadmeRowsSwift() throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().path
  let readme = try String(contentsOfFile: root + "/README.md", encoding: .utf8)
  let rows = try String(
    contentsOfFile: root + "/Tests/AcceptanceTests/ReadmeRows.swift", encoding: .utf8)
  #expect(readme.contains("```swift\n\(rows)```\n"))
}

@Test func readmesExampleWritesThePageItShows() {
  #expect(
    html
      == #"<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>Subscribe</title></head><body>"#
      + #"<ul><li>One letter a month</li><li>No tracking</li></ul><form action="/subscribe" method="post">"#
      + #"<p><label for="email">Email</label><input name="email" required type="email" id="email"></p>"#
      + #"<p>Read the <a href="/privacy">privacy note</a> first.</p><button type="submit">Subscribe</button>"#
      + #"</form></body></html>"#)
}

@Test func readmesExamplePassesTheCheck() {
  #expect(page.check() == [])
}

@Test func readmesRefusalLineIsWhatTheCheckWrites() throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().path
  let readme = try String(contentsOfFile: root + "/README.md", encoding: .utf8)
  let page = Document(
    lang: "en", head: Head(title: "Jobs"),
    body: Body(children: [
      Main(children: [
        Form(children: [
          Button(
            type: .submit,
            children: [
              A(href: "/jobs", children: ["Jobs"], fileID: "Pages/Jobs.swift", line: 42)
            ])
        ])
      ])
    ]))
  let lines = page.check().map(\.withValue)
  #expect(
    lines == [
      "Pages/Jobs.swift:42: body > main > form > button > a: interactive content inside <button>: move the <a> out of the <button>"
    ])
  #expect(readme.contains("```\n" + lines.joined(separator: "\n") + "\n```"))
}

/// The levels a page may nest are read from the refusal of one past them.
@Test func readmesNestingLimitIsTheOneThePageIsRefusedAt() throws {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().path
  let readme = try String(contentsOfFile: root + "/README.md", encoding: .utf8)
  let deep = (0..<200).reduce(Div(children: [])) { inner, _ in Div(children: [inner]) }
  let limits = deep.check().compactMap {
    $0.rule.firstMatch(of: /nested deeper than ([0-9]+) elements/).map { String($0.output.1) }
  }
  let limit = try #require(limits.first)
  #expect(readme.contains(try Regex("nested past\\s+\(limit) levels")), "it is \(limit)")
}
