#!/bin/zsh
# Runs the Linux binaries of build-linux.sh on several distributions, in containers: x86_64 runs
# emulated with Rosetta. Each one shows the version, and with a login also searches and downloads
# a track in AAC, which needs the Hi-Res login, and in FLAC.
#
# Usage: ./test-linux.sh [x86_64|aarch64 ...]   Without an architecture, it tests both.
# Set TIDAL_LINUX_CONFIG to a folder with a Linux login, the folder XDG_CONFIG_HOME points to
# when running `tidal login` on Linux: it holds de.melgu.TidalSwift.cli. Without it, only the
# version is checked. TIDAL_CONTAINER=docker uses Docker instead of Apple's container tool.

set -euo pipefail
cd "$(dirname "$0")"

runtime=${TIDAL_CONTAINER:-container}
architectures=(x86_64 aarch64)
(( $# == 0 )) || architectures=($@)
# Arch Linux has no image for ARM
distributions=(alpine:latest debian:12 debian:13 ubuntu:24.04 fedora:latest opensuse/tumbleweed:latest archlinux:latest)
version=$(sed -nE 's/^let toolVersion = "(.*)"$/\1/p' Sources/tidal/Tidal.swift)

config=()
if [[ -n ${TIDAL_LINUX_CONFIG:-} ]]; then
	[[ -d $TIDAL_LINUX_CONFIG/de.melgu.TidalSwift.cli ]] || { echo "No login in $TIDAL_LINUX_CONFIG/de.melgu.TidalSwift.cli." >&2; exit 1; }
	config=(-v "$TIDAL_LINUX_CONFIG:/config" -e XDG_CONFIG_HOME=/config)
fi

# Container images leave out the CA certificates a normal installation has, which HTTPS needs
script='
set -eu
if command -v apt-get >/dev/null; then apt-get update -qq && apt-get install -y -qq ca-certificates
elif command -v dnf >/dev/null; then dnf install -y -q ca-certificates
elif command -v zypper >/dev/null; then
	# Foundation looks for the certificates in a few places, without the one of openSUSE, so users
	# there have to link it the same way
	zypper -q -n install ca-certificates && ln -s /etc/ssl/ca-bundle.pem /etc/ssl/cert.pem
elif command -v pacman >/dev/null; then pacman -Sy --noconfirm -q ca-certificates
elif command -v apk >/dev/null; then apk add -q ca-certificates
fi >/dev/null 2>&1 || echo "Could not install the CA certificates" >&2
[ "$(/tidal/tidal --version)" = "$VERSION" ] || { echo "Version $(/tidal/tidal --version) instead of $VERSION"; exit 1; }
[ -d /config ] || exit 0
/tidal/tidal search "Daft Punk Around the World" | grep -q "Around the World" || { echo "Search failed"; exit 1; }
cd /tmp
mkdir aac flac
/tidal/tidal download 124211 --type track --quality low96 --out aac >/dev/null
/tidal/tidal download 124211 --type track --quality high --out flac >/dev/null
[ -s "$(ls aac/*.m4a)" ] && [ -s "$(ls flac/*.flac)" ] || { echo "Download failed"; exit 1; }
'

failures=0
for architecture in $architectures; do
	binary=.build/linux/out/Products/Release-staticlinux-$architecture/tidal
	[[ -x $binary ]] || { echo "No $architecture binary. Run ./build-linux.sh first." >&2; exit 1; }
	platform=${${architecture/x86_64/amd64}/aarch64/arm64}
	for distribution in $distributions; do
		[[ $distribution != archlinux:* || $architecture == x86_64 ]] || continue
		printf '%-30s %-8s ' $distribution $architecture
		if output=$("$runtime" run --rm --platform linux/$platform -v "$PWD/${binary:h}:/tidal" $config -e VERSION="$version" $distribution sh -c "$script" 2>&1); then
			echo ok
		else
			echo failed
			# Without the progress lines of the container tool
			print -r -- "$output" | sed -e '/^\[/d' -e 's/^/    /' | tail -5
			failures=$((failures + 1))
		fi
	done
done
(( failures == 0 ))
