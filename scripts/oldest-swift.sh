#!/usr/bin/env bash
# Decision 65. A site that depends on the last commit of this checkout, as on a released package, is built and run with the
# oldest Swift that Package.swift takes, its first line: the library, the plugin and the lint it runs. The repository itself
# does not build with that one, as the warning group ExplicitSendable of its settings is of a later Swift, and SwiftPM
# leaves a dependency's warning settings out. .github/workflows/oldest-swift.yml calls this in the container
# swift:<that version>-noble; by hand it is, in the checkout:
#   docker run --rm -v "$PWD:/typed-html:ro" swift:<that version>-noble /typed-html/scripts/oldest-swift.sh
# Nothing is written in the checkout.
set -euo pipefail
usage="usage: scripts/oldest-swift.sh [--any-swift]; --any-swift takes the swift on PATH whatever its version, which tries this script and says nothing of the oldest Swift"
any=
if (($# > 1)) || [[ ${1---any-swift} != --any-swift ]]; then
  echo "oldest-swift: unknown argument \"${*: -1}\"; $usage" >&2
  exit 2
elif (($# == 1)); then
  any=yes
fi
cd "$(dirname "$0")/.."
first=$(head -n 1 Package.swift)
[[ $first =~ ^//\ swift-tools-version:\ ([0-9]+\.[0-9]+)$ ]] || {
  echo "oldest-swift: the first line of Package.swift is \"$first\", not \"// swift-tools-version: <major>.<minor>\", which says the oldest Swift the package takes: write it so" >&2
  exit 1
}
oldest=${BASH_REMATCH[1]}
compiler=$(swift --version 2>&1) || {
  echo "oldest-swift: swift --version failed saying \"$compiler\": put Swift $oldest on PATH" >&2
  exit 1
}
[[ $compiler =~ Swift\ version\ ([0-9]+\.[0-9]+)[^$'\n']* ]] || {
  echo "oldest-swift: swift --version says \"$compiler\", which names no \"Swift version <major>.<minor>\": put Swift $oldest on PATH" >&2
  exit 1
}
here=${BASH_REMATCH[0]}
if [[ ${BASH_REMATCH[1]} != "$oldest" ]]; then
  [[ -n $any ]] || {
    echo "oldest-swift: the swift on PATH is $here, and the oldest that Package.swift takes is $oldest: run this in the container swift:$oldest-noble, as this script's first lines say (and where Package.swift's first line was changed, write its version in .github/workflows/oldest-swift.yml too), or give --any-swift to try the script alone" >&2
    exit 1
  }
  echo "oldest-swift: --any-swift: this run says nothing of Swift $oldest, the oldest that Package.swift takes"
fi
folder=$(mktemp -d)
trap 'rm -rf "$folder"' EXIT
# In a container the checkout is another user's, and git reads such a one only where a config of the user's or the system's
# names it; SwiftPM's own git reads this file too.
printf '[safe]\n\tdirectory = %s\n\tdirectory = %s/.git\n' "$PWD" "$PWD" >"$folder/gitconfig"
export GIT_CONFIG_GLOBAL="$folder/gitconfig"
revision=$(git rev-parse HEAD) || {
  echo "oldest-swift: git names no commit of $PWD, as it says above, and the site takes the package by its last commit: run this in a clone of the repository" >&2
  exit 1
}
changed=$(git status --porcelain)
[[ -z $changed ]] ||
  printf 'oldest-swift: not committed, so not in what the site takes:\n%s\n' "$changed"
# SwiftPM names a package by the last part of its address, in lowercase.
name=$(basename "$PWD")
site="$folder/site"
mkdir -p "$site/Sources/Site"
cp Tests/OldestSwift/main.swift "$site/Sources/Site/"
cp Tests/OldestSwift/typedhtml-lint.txt "$site/"
cat >"$site/Package.swift" <<MANIFEST
$first
import PackageDescription

let package = Package(
  name: "site",
  platforms: [.macOS(.v15)],
  dependencies: [.package(url: "file://$PWD", revision: "$revision")],
  targets: [
    .executableTarget(
      name: "Site", dependencies: [.product(name: "TypedHTML", package: "${name,,}")],
      swiftSettings: [.treatAllWarnings(as: .error)],
      plugins: [.plugin(name: "TypedHTMLLint", package: "${name,,}")])
  ]
)
MANIFEST
echo "oldest-swift: building Tests/OldestSwift with $here, on file://$PWD at $revision"
SECONDS=0
build=(swift build --package-path "$site" --cache-path "$folder/cache")
# Both streams, as SwiftPM writes what the compiler refused on either, and at once, as the build takes minutes.
"${build[@]}" 2>&1 | tee "$folder/said" || {
  echo "oldest-swift: the site does not build with $here (${SECONDS}s): mend the first error above; one in a file of the package is in this checkout too, under the same path after checkouts/$name/" >&2
  exit 1
}
grep -qF "typedhtml-lint: 1 files" "$folder/said" || {
  echo "oldest-swift: the site was built and typedhtml-lint did not say that it read its one file: look at Plugins/TypedHTMLLint/plugin.swift, and at what the build says of the plugin above" >&2
  exit 1
}
bin=$("${build[@]}" --show-bin-path)
got=$("$bin/Site") || {
  code=$?
  printf '%s\n' "$got" >&2
  echo "oldest-swift: the site was built with $here but exited $code: mend what it printed above" >&2
  exit 1
}
want=$(cat Tests/OldestSwift/page.html)
[[ $got == "$want" ]] || {
  echo "oldest-swift: the site built with $here printed \"$got\", not \"$want\": mend the rendering in Sources/TypedHTML or, where the new output is meant, Tests/OldestSwift/page.html" >&2
  exit 1
}
echo "oldest-swift: a site that depends on the package builds with the plugin and runs with $here (${SECONDS}s)"
