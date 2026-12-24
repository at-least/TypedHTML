#!/usr/bin/env bash
# Decision 34. Compiles the library for musl with the Static Linux SDK, for both processors, for a site that deploys a
# static binary, as most need not. It is a debug build, which is no binary to deploy: what the compiler refuses under
# that SDK it refuses in either configuration. A Swift SDK builds only with the compiler of its own release, so the SDK
# is the one of the swift on PATH: where it is not installed, swift.org is asked for its version and checksum, and it is
# installed for the user, some 290 MB to download.
set -euo pipefail
(($# == 0)) || {
  echo "static-linux: unknown argument \"$1\"; usage: scripts/static-linux.sh" >&2; exit 2
}
cd "$(dirname "$0")/.."
compiler=$(swift --version)
release=$(grep -oE 'swift-[0-9.]+-RELEASE' <<<"$compiler" | head -n 1) || {
  echo "static-linux: swift --version says \"${compiler//$'\n'/; }\", which names no swift-<x.y.z>-RELEASE, and swift.org has a Static Linux SDK for a release alone: put a release of swift.org's on PATH" >&2
  exit 1
}
sdks=$(swift sdk list)
sdk=$(grep -E "^${release}_static-linux-" <<<"$sdks" | tail -n 1) || {
  releases=https://www.swift.org/api/v1/install/releases.json
  known=$(curl -fsSL -m 60 "$releases") || {
    echo "static-linux: $releases did not answer, as curl says above: run this again later" >&2
    exit 1
  }
  found=$(jq -r --arg tag "$release" \
    '.[] | select(.tag == $tag).platforms[] | select(.platform == "static-sdk") | "\(.version) \(.checksum)"' <<<"$known")
  [[ $found =~ ^([0-9.]+)\ ([0-9a-f]{64})$ ]] || {
    echo "static-linux: $releases gives \"$found\" as the version and checksum of $release's Static Linux SDK, not one of each: read its entry of that tag, and mend how this script reads it" >&2
    exit 1
  }
  sdk=${release}_static-linux-${BASH_REMATCH[1]}
  echo "static-linux: $sdk was not installed: installing it from swift.org"
  swift sdk install --checksum "${BASH_REMATCH[2]}" \
    "https://download.swift.org/${release,,}/static-sdk/$release/$sdk.artifactbundle.tar.gz"
}
for arch in x86_64 aarch64; do
  # not .build, which holds the build the tests run; not --quiet, which hides the compiler's errors too
  swift build --swift-sdk "$sdk" --triple "$arch-swift-linux-musl" --scratch-path .build/static-linux \
    --product TypedHTML
  echo "static-linux: TypedHTML builds for $arch-swift-linux-musl with $sdk"
done
