import TypedHTML

// scripts/plugin.sh writes this target's stylesheet, and builds with it missing, whole, without .wide and whole again.
func styled() -> P {
  P(class: ["card", "wide"], children: [])
}
