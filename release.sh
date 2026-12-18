#!/bin/zsh
# Releases a new version: sets the version in the code, builds a universal binary for macOS, static
# binaries for Linux and one for Windows and checks them, commits and tags, pushes, creates the
# GitHub release with the binaries, and updates the Homebrew formula.
#
# Usage: ./release.sh <version> [--notes <file>], e.g. ./release.sh 1.1.0
#   --notes  Release notes in Markdown. Without it, the notes are written in the editor ($VISUAL,
#            $EDITOR or TextEdit), from a template listing the commits since the last release.
# Run it on main with a clean working copy. It needs gh, logged in, a clone of melgu/homebrew-tap
# at ../homebrew-tap (or TIDAL_TAP_DIR), also on main and clean, and Apple's container tool, running,
# for the Linux build (or Docker with TIDAL_CONTAINER=docker). With TIDAL_LINUX_CONFIG, the Linux
# test also searches and downloads, see test-linux.sh. The Windows build runs on the PC that
# TIDAL_WINDOWS_HOST names, see build-windows.sh.

set -euo pipefail
cd "$(dirname "$0")"

fail() {
	echo "$1" >&2
	exit 1
}

usage="Usage: $0 <version> [--notes <file>], e.g. $0 1.1.0"
version=""
notes_input=""
while (( $# )); do
	case $1 in
		--notes)
			(( $# >= 2 )) || fail $usage
			notes_input=$2
			shift
			;;
		-*) fail $usage ;;
		*)
			[[ -z $version ]] || fail $usage
			version=$1
			;;
	esac
	shift
done
[[ $version =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]] || fail $usage
[[ -z $notes_input || -f $notes_input ]] || fail "No notes at $notes_input."
tap=${TIDAL_TAP_DIR:-../homebrew-tap}
formula=$tap/Formula/tidalswift-cli.rb

[[ $(git branch --show-current) == main ]] || fail "Releases are made from main."
[[ -z $(git status --porcelain) ]] || fail "Commit or stash the changes first."
git fetch -q origin
git merge-base --is-ancestor origin/main main || fail "main is behind origin/main. Pull first."
! git rev-parse -q --verify "refs/tags/$version" >/dev/null || fail "Tag $version exists already."
# A released version has to build for everyone, which a dependency on a local folder doesn't
! grep -q '\.package(path:' Package.swift || fail "Package.swift depends on a local package. Point it to the release first."
gh auth status >/dev/null 2>&1 || fail "Log in with gh auth login first."
[[ -f $formula ]] || fail "No formula at $formula. Clone melgu/homebrew-tap there or set TIDAL_TAP_DIR."
[[ $(git -C "$tap" branch --show-current) == main && -z $(git -C "$tap" status --porcelain) ]] || fail "The tap at $tap has to be on main and clean."
git -C "$tap" pull -q --ff-only
runtime=${TIDAL_CONTAINER:-container}
"$runtime" image ls >/dev/null 2>&1 || fail "$runtime isn't running. Start it with container system start (or Docker), as the Linux build needs it."
[[ -n ${TIDAL_WINDOWS_HOST:-} ]] || fail "Set TIDAL_WINDOWS_HOST to the Windows PC as user@host, as the Windows build runs there."
ssh -o BatchMode=yes -o ConnectTimeout=10 "$TIDAL_WINDOWS_HOST" "where swift" >/dev/null 2>&1 || fail "Can't reach Swift on $TIDAL_WINDOWS_HOST over SSH."

# Asked first, so leaving the editor without notes doesn't leave a half-made release behind
previous=$(git describe --tags --abbrev=0 2>/dev/null || true)
# Kept until the release is made, so a failed run continues with the notes written already
notes=${TMPDIR:-/tmp}/tidal-release-notes-$version.md
if [[ -n $notes_input ]]; then
	cp "$notes_input" "$notes"
else
	[[ -t 0 ]] || fail "Pass the release notes with --notes <file>, as there's no terminal for the editor."
	commits=$(git log --format='- %s' ${previous:+$previous..}HEAD)
	[[ -f $notes ]] && echo "Continuing with the notes from the last run." || cat >|$notes <<-EOF
	New
	-

	Improvements
	-

	Fixes
	-

	<!--
	Release notes for tidal $version, in Markdown, for people using the tool: what changed for them,
	not how. Delete the sections you don't need. This comment is left out.

	Commits since ${previous:-the first one}:
	$commits
	-->
	EOF
	editor=${VISUAL:-${EDITOR:-}}
	if [[ -n $editor ]]; then
		${=editor} "$notes"
	else
		echo "Quit TextEdit when you're done."
		open -W -t "$notes"
	fi
fi
body=$(perl -0pe 's/<!--.*?-->\n?//gs' "$notes")
# Template lines that weren't filled in
! grep -qxE -- '-[[:space:]]*' <<<"$body" || fail "The notes still have empty \"-\" lines. Fill them in or delete them. They're in $notes."
grep -q '[^[:space:]]' <<<"$body" || fail "The notes are empty."

# The version is compiled in, as the binary can't read it from git
version_file=Sources/tidal/Tidal.swift
# Undo the change if anything before the commit fails
trap 'git checkout -- "$version_file"' EXIT
sed -i '' -E "s/^let toolVersion = \".*\"$/let toolVersion = \"$version\"/" "$version_file"
grep -qx "let toolVersion = \"$version\"" "$version_file" || fail "Couldn't set the version in $version_file."

binary=$(./build.sh universal | tee /dev/stderr | tail -n 1)
built=$("$binary" --version)
[[ $built == $version ]] || fail "The build reports version $built instead of $version."
[[ $(lipo -archs "$binary") == *arm64* && $(lipo -archs "$binary") == *x86_64* ]] || fail "The build isn't universal."

# Both architectures, in the order build-linux.sh prints them
linux_binaries=(${(f)"$(./build-linux.sh x86_64 aarch64)"})
(( ${#linux_binaries} == 2 )) || fail "The Linux build didn't make two binaries."
# Checks the version, and with TIDAL_LINUX_CONFIG also searches and downloads
./test-linux.sh || fail "The Linux binaries failed their test."
windows_binary=$(./build-windows.sh | tail -n 1)
# Checks the version, and with a login on the PC also searches and downloads
./test-windows.sh || fail "The Windows binary failed its test."
trap - EXIT

# The archives Homebrew downloads, with the license the GPL asks to ship alongside
dist=.build/dist
[[ ! -e $dist ]] || trash "$dist"
typeset -A archives checksums
for platform built_binary in macos "$binary" linux-x86_64 "${linux_binaries[1]}" linux-aarch64 "${linux_binaries[2]}"; do
	folder=$dist/$platform/tidal-$version
	mkdir -p "$folder"
	cp "$built_binary" LICENSE README.md "$folder/"
	archives[$platform]=$dist/tidal-$version-$platform.tar.gz
	COPYFILE_DISABLE=1 tar -czf "${archives[$platform]}" -C "$dist/$platform" "tidal-$version"
	checksums[$platform]=$(shasum -a 256 "${archives[$platform]}" | cut -d ' ' -f 1)
done
# A zip file for Windows, which opens it without extra tools
folder=$dist/windows-x86_64/tidal-$version
mkdir -p "$folder"
cp "$windows_binary" LICENSE README.md "$folder/"
archives[windows-x86_64]=$PWD/$dist/tidal-$version-windows-x86_64.zip
(cd "${folder:h}" && zip -q -r -X "${archives[windows-x86_64]}" "tidal-$version")

if ! git diff --quiet; then
	git commit -q -m "Bump version to $version" -- "$version_file"
fi
git tag -a "$version" -m "$version"
git push -q origin main "$version"

gh release create "$version" "${archives[macos]}" "${archives[linux-x86_64]}" "${archives[linux-aarch64]}" "${archives[windows-x86_64]}" --title "$version" --notes "$body" --verify-tag
trash "$notes"

# Written whole, as it has an archive and checksum per platform
downloads=https://github.com/melgu/TidalSwiftCLI/releases/download/$version
cat >|"$formula" <<EOF
class TidalswiftCli < Formula
  desc "Command-line tool and MCP server for Tidal"
  homepage "https://github.com/melgu/TidalSwiftCLI"
  license "GPL-3.0-only"

  # brew style allows url and sha256 in conditionals, but not in on_macos and on_linux
  if OS.mac?
    url "$downloads/tidal-$version-macos.tar.gz"
    sha256 "${checksums[macos]}"
  elsif Hardware::CPU.intel?
    url "$downloads/tidal-$version-linux-x86_64.tar.gz"
    sha256 "${checksums[linux-x86_64]}"
  else
    url "$downloads/tidal-$version-linux-aarch64.tar.gz"
    sha256 "${checksums[linux-aarch64]}"
  end

  on_macos do
    depends_on macos: :sequoia
  end

  def install
    bin.install "tidal"
    generate_completions_from_executable(bin/"tidal", "--generate-completion-script")
  end

  test do
    assert_equal version.to_s, shell_output("#{bin}/tidal --version").strip
  end
end
EOF
brew style "$formula" || fail "brew style found problems in $formula. Fix and push it by hand, the release itself is made."
git -C "$tap" commit -q -m "tidalswift-cli $version" -- Formula/tidalswift-cli.rb
git -C "$tap" push -q

echo "Released $version. Update with: brew upgrade tidalswift-cli"
