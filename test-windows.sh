#!/bin/zsh
# Runs the tidal.exe of build-windows.sh on the Windows PC, from a folder of its own and with only
# Windows' folders in Path, so it can't load anything from the Swift installation. It shows the
# version, and with a login on the PC also searches and downloads a track in AAC, which needs the
# Hi-Res login, and in FLAC.
#
# Usage: ./test-windows.sh
# Set TIDAL_WINDOWS_HOST as for build-windows.sh. Log in on the PC with tidal login to test
# downloads; without a login, only the version is checked.

set -euo pipefail
cd "$(dirname "$0")"

host=${TIDAL_WINDOWS_HOST:?Set TIDAL_WINDOWS_HOST to the Windows PC as user@host.}
binary=.build/windows/tidal.exe
[[ -f $binary ]] || { echo "No tidal.exe. Run ./build-windows.sh first." >&2; exit 1; }
version=$(sed -nE 's/^let toolVersion = "(.*)"$/\1/p' Sources/tidal/Tidal.swift)

on_windows() {
	ssh -o BatchMode=yes "$host" "$@" 2> >(grep -v -i -E 'post-quantum|upgraded|store now|pq.html' >&2)
}

folder='%USERPROFILE%\tidal-test'
on_windows "(if exist $folder rmdir /s /q $folder) & mkdir $folder\\aac $folder\\flac"
scp -q -o BatchMode=yes $binary "${host}:tidal-test/tidal.exe" 2> >(grep -v -i -E 'post-quantum|upgraded|store now|pq.html' >&2)
run="set Path=%SystemRoot%\\System32;%SystemRoot%& cd /d $folder &&"

built=$(on_windows "$run tidal.exe --version" | tr -d '\r')
[[ $built == $version ]] || { echo "Version $built instead of $version" >&2; exit 1; }
echo "Version $built ok"

if ! on_windows "$run tidal.exe me" >/dev/null 2>&1; then
	echo "No login on the PC, so only the version was checked." >&2
	exit 0
fi
on_windows "$run tidal.exe search \"Daft Punk Around the World\"" | grep -q "Around the World" || { echo "Search failed" >&2; exit 1; }
echo "Search ok"
on_windows "$run tidal.exe download 124211 --type track --quality low96 --out aac >nul && tidal.exe download 124211 --type track --quality high --out flac >nul && dir /b aac\\*.m4a flac\\*.flac" >/dev/null \
	|| { echo "Download failed" >&2; exit 1; }
echo "Downloads ok"
on_windows "rmdir /s /q $folder"
