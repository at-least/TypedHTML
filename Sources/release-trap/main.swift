import TypedHTML

// Decision 32: each trap as a site meets it, in the build a server runs; scripts/release-trap.sh names the case.
switch CommandLine.arguments.dropFirst().first {
case "require":
  _ = Hx(request: .delete("/jobs/1"), confirm: " ")  // trap: require
case "fail":
  _ = Hx(confirm: "Sure?").confirming("Delete this job?")  // trap: fail
default:
  print("usage: release-trap require|fail")
}
