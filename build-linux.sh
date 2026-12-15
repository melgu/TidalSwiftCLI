#!/bin/zsh
# Builds tidal for Linux on a Mac, in a container with the Static Linux SDK, which links everything
# into the binary: it runs on any distribution without dependencies. ffmpeg is the only optional one,
# for videos.
#
# Usage: ./build-linux.sh [x86_64|aarch64 ...]   Without an architecture, it builds both.
# It needs Apple's container tool (brew install container, then container system start), or Docker
# with TIDAL_CONTAINER=docker. The SDK is downloaded once to .build/linux/sdks. It prints the
# path of each binary.

set -euo pipefail
cd "$(dirname "$0")"

# The SDK has to match the Swift version exactly. To update both, take the version, the SDK version
# and its checksum from https://www.swift.org/api/v1/install/releases.json.
swift_version=6.4.3
sdk_version=0.1.0
sdk_checksum=529e6982974de78793c8348c1459105a772f54b464a51edf074e5b9c4bfe7c73
sdk_url=https://download.swift.org/swift-$swift_version-release/static-sdk/swift-$swift_version-RELEASE/swift-$swift_version-RELEASE_static-linux-$sdk_version.artifactbundle.tar.gz

runtime=${TIDAL_CONTAINER:-container}
architectures=(x86_64 aarch64)
(( $# == 0 )) || architectures=($@)
for architecture in $architectures; do
	[[ $architecture == (x86_64|aarch64) ]] || { echo "Usage: $0 [x86_64|aarch64 ...]" >&2; exit 64; }
done

# One script for the container, so the SDK is installed and both architectures built in one start
script='
set -eu
sdks=/src/.build/linux/sdks
swift sdk list --swift-sdks-path "$sdks" | grep -qx "$SDK_NAME" || swift sdk install "$SDK_URL" --checksum "$SDK_CHECKSUM" --swift-sdks-path "$sdks" >&2
for architecture in $ARCHITECTURES; do
	options="-c release --scratch-path /src/.build/linux --swift-sdks-path $sdks --swift-sdk $architecture-swift-linux-musl -Xlinker -s"
	swift build $options >&2
	echo "$(swift build $options --show-bin-path)/tidal"
done
'
binaries=$("$runtime" run --rm --cpus 6 --memory 8G \
	-v "$PWD:/src" -w /src \
	-e SDK_NAME="swift-$swift_version-RELEASE_static-linux-$sdk_version" \
	-e SDK_URL="$sdk_url" -e SDK_CHECKSUM="$sdk_checksum" -e ARCHITECTURES="$architectures" \
	swift:$swift_version sh -c "$script")

# From paths in the container to paths here
for binary in ${(f)binaries}; do
	echo "$PWD/${binary#/src/}"
done
