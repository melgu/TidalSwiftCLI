#!/bin/zsh
# Builds tidal for Windows on x86_64, on a Windows PC over SSH, as Swift can't cross-compile for
# Windows from a Mac. The Swift runtime and Foundation are linked into tidal.exe, so it only needs
# the Visual C++ runtime (VCRUNTIME140.dll and MSVCP140.dll), which nearly every Windows has.
# ffmpeg is optional, for videos. There's no MCP server on Windows.
#
# Usage: ./build-windows.sh
# Set TIDAL_WINDOWS_HOST to the PC as user@host. It needs OpenSSH Server, logging in with a key, and
# Swift with the Visual Studio Build Tools. It builds the working copy in %USERPROFILE%\tidal-release
# and prints the path of tidal.exe, copied to .build/windows.

set -euo pipefail
cd "$(dirname "$0")"

host=${TIDAL_WINDOWS_HOST:?Set TIDAL_WINDOWS_HOST to the Windows PC as user@host.}
remote='%USERPROFILE%\tidal-release'

# Without the warnings newer OpenSSH clients print for the older server of Windows
on_windows() {
	ssh -o BatchMode=yes "$host" "$@" 2> >(grep -v -i -E 'post-quantum|upgraded|store now|pq.html' >&2)
}

# A new copy of the sources, while .build stays for incremental builds
on_windows "(if not exist $remote mkdir $remote) && cd /d $remote && (if exist Sources rmdir /s /q Sources)" >&2
git ls-files -z | COPYFILE_DISABLE=1 tar -cf - --null -T - | on_windows "tar -xf - -C $remote" >&2

# The static libraries of curl and libxml2 come with the SDK, but under other names than
# FoundationNetworking and FoundationXML ask for, so a folder gives them those names
libraries='%SDKROOT%usr\lib\swift_static\windows\x86_64'
on_windows "cd /d $remote && (if not exist static mkdir static) && copy /y $libraries\libcurl.lib static\curl.lib >nul && copy /y $libraries\libxml2s.lib static\xml2.lib >nul" >&2
# What curl and libxml2 need in turn
linker_options="-Xlinker -libpath:static"
for library in zlibstatic brotlidec brotlicommon ws2_32 crypt32 wldap32 normaliz bcrypt advapi32 secur32 iphlpapi; do
	linker_options+=" -Xlinker $library.lib"
done
on_windows "cd /d $remote && swift build -c release --static-swift-stdlib $linker_options" >&2 \
	|| { echo "The Windows build failed." >&2; exit 1; }

mkdir -p .build/windows
scp -q -o BatchMode=yes "${host}:tidal-release/.build/release/tidal.exe" .build/windows/tidal.exe 2> >(grep -v -i -E 'post-quantum|upgraded|store now|pq.html' >&2)
echo "$PWD/.build/windows/tidal.exe"
