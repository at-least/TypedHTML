#!/usr/bin/env bash
# Decision 34. The Static Linux SDK has no Swift Testing, so the tests run under the image's glibc; StackTests give
# their threads musl's 128 KB.
set -euo pipefail
cd "$(dirname "$0")/.."
swift_version=6.4.2
toolchain=~/Library/Developer/Toolchains/swift-$swift_version-RELEASE.xctoolchain
sdk=swift-$swift_version-RELEASE_static-linux-0.1.0
image=swift:$swift_version
swift=$toolchain/usr/bin/swift
[[ -x $swift ]] || {
  echo "linux: missing the swift.org toolchain $swift_version at $toolchain: install it from https://www.swift.org/install/macos/" >&2
  exit 1
}
sdks=$("$swift" sdk list)
grep -qx "$sdk" <<<"$sdks" || {
  echo "linux: missing the Static Linux SDK $sdk: install it with $swift sdk install, as https://www.swift.org/documentation/articles/static-linux-getting-started.html says" >&2
  exit 1
}
for arch in x86_64 aarch64; do
  # Not .build: it holds the Xcode toolchain's macOS build.
  "$swift" build --swift-sdk "$arch-swift-linux-musl" --scratch-path .build/static-linux --product TypedHTML --quiet
  echo "linux: TypedHTML builds for $arch-swift-linux-musl"
done
# The container's .build is a named volume kept between runs: a fresh build took 9 s of the step's 11. One per
# checkout, as two checkouts' runs would build into one at once. `docker volume rm <volume>` starts it over.
volume=TypedHTML-$(basename "$PWD")-linux-build
out=$(docker run --rm -v "$PWD":/src:ro -v "$volume":/build/.build "$image" bash -c '
  set -euo pipefail
  tar -C /src --exclude=./.build --exclude=./Gate -cf - . | tar -C /build -xf -
  cd /build
  swift test 2>&1
  swift run typedhtml-lint Sources/TypedHTML 2>&1
  scripts/plugin.sh 2>&1' 2>&1) || {
  grep -vE '^(◇|✔)|\) started\.$' <<<"$out" >&2
  echo "linux: swift test, typedhtml-lint or the plugin failed in $image" >&2
  exit 1
}
tests=$(grep -E '^✔ Test run with [0-9]+ tests' <<<"$out" | awk '{s += $5} END {print s}')
arch=$(docker image inspect "$image" --format '{{.Architecture}}')
echo "linux: $tests tests passed in $image ($arch)"
grep -E '^(typedhtml-lint|plugin): ' <<<"$out" | sed 's/^/linux: /'
