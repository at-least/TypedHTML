import TypedHTML

// A target with warnings as errors: its settings pass, and its class literal shows the lint ran on it.
func settled() -> P {
  P(class: ["two words"], children: [])
}
