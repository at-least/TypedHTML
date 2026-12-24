import TypedHTML

let copyLabel: Words = "Copy link"

func copyButton(for title: Words) -> Button {
  Button(type: .button, aria: ARIA(label: "\(copyLabel) to \(title)"), children: [copyLabel])
}
