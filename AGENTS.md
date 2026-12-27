# Repository Guidelines

## About This Project

TidalSwiftCLI is the `tidal` command line tool for Tidal, built on [TidalSwiftLib](https://github.com/melgu/TidalSwiftLib). It searches, lists artist releases and new releases, edits playlists, their folders and favorites, backs up and restores the account, downloads, and runs as an MCP server (`tidal mcp`).

## Project Structure & Module Organization

`Sources/tidal` holds the executable target. `Commands` holds the argument parsing and text output, `MCP` the MCP server (`tidal mcp`, on stdio, where stdout carries only protocol messages), and `Operations` the logic both share. Add new features to `Operations` first, then expose them in both the commands and the MCP tools.
The tool keeps its own login under the Keychain service `de.melgu.TidalSwift.cli`, apart from the app's.

Dependencies: TidalSwiftLib, `swift-argument-parser`, and the MCP `swift-sdk`. The MCP SDK doesn't build on Windows and has no stdio transport there, so `Package.swift` links it only on macOS and Linux, and the MCP sources and `MCPCommand` sit behind `#if canImport(MCP)`. The fix for building it on Windows is merged upstream (modelcontextprotocol/swift-sdk#496, after 1.0.0) and a Windows stdio transport is proposed in #497; once both are released, MCP can be enabled on Windows too. SDK 1.0 needs macOS 15, which is why the tool does.

Windows: the tool builds there without MCP. There's no cross-compiling from the Mac, so build and test on a Windows machine with Swift installed. Print paths with `URL.platformPath`, which writes `C:\Users` rather than `/C:/Users` there, and check for a terminal with `isTerminal(_:)`, as Windows names `isatty` `_isatty`.

## Architecture

API calls go through TidalSwiftLib's `Session`. Changes the tool needs in the library belong in the TidalSwiftLib repo, and need a new library version before the tool can depend on them.

Output: text by default, JSON with `--json`, both on stdout. Messages and progress go to stderr, so piping the output keeps working. In `tidal mcp`, stdout is reserved for protocol messages, so nothing else may print there.

## Build, Test, and Development Commands

- `./build.sh [debug|release|universal|install]`
  Build the tool and sign it with the development certificate. `universal` builds release for Apple silicon and Intel in one binary, as the releases ship it. Use this instead of plain `swift build`: an ad hoc signed build counts as a new app to the Keychain and asks for access after every build. `install` builds release and copies it to `/usr/local/bin` (or `TIDAL_INSTALL_DIR`), so the installed `tidal` and MCP clients using it aren't affected by development builds. It also installs zsh completion.
- `./build-linux.sh [x86_64|aarch64 ...]`
  Build static Linux binaries on the Mac, for both architectures without arguments, in a `swift` container with the Static Linux SDK (downloaded once to `.build/linux/sdks`). They link everything in, so they run on any distribution; ffmpeg is the only optional dependency, for videos. It needs Apple's `container` tool (`brew install container`), or Docker with `TIDAL_CONTAINER=docker`. The Swift version and the SDK's URL and checksum are pinned in the script and have to match exactly.
- `./test-linux.sh [x86_64|aarch64 ...]`
  Run the Linux binaries on Alpine, Debian, Ubuntu, Fedora, openSUSE and Arch Linux in containers, x86_64 emulated with Rosetta. It checks the version, and with `TIDAL_LINUX_CONFIG` set to a folder with a Linux login (what `XDG_CONFIG_HOME` pointed to for `tidal login` on Linux) also a search and an AAC and FLAC download. On Linux, Foundation finds the CA certificates only in a fixed list of paths, which misses openSUSE's `/etc/ssl/ca-bundle.pem`.
- `./build-windows.sh`
  Build `tidal.exe` on the Windows PC that `TIDAL_WINDOWS_HOST` (`user@host`) names, over SSH, as Swift can't cross-compile for Windows from a Mac; it copies the working copy to `%USERPROFILE%\tidal-release` there and the result to `.build/windows/tidal.exe`. It links the Swift runtime and Foundation statically, which needs curl's and libxml2's static libraries from the SDK under the names Foundation asks for and the libraries they use, so `tidal.exe` only needs the Visual C++ runtime. The PC needs OpenSSH Server with key login and Swift with the Visual Studio Build Tools.
- `./test-windows.sh`
  Run that `tidal.exe` on the PC, from its own folder with only Windows' folders in `Path`. It checks the version, and with a login on the PC (`tidal login` there) also a search and an AAC and FLAC download.
- `./release.sh <version> [--notes <file>]`
  Release a new version: asks for the release notes first, in the editor from a template listing the commits since the last release, or from the given file. They're hand-written Markdown for people using the tool, in sections like New, Improvements and Fixes. Then it sets `toolVersion` in `Tidal.swift`, builds a universal binary and checks its version and architectures, builds the Linux binaries with `build-linux.sh` and runs `test-linux.sh` on them (pass `TIDAL_LINUX_CONFIG` for the full test), builds `tidal.exe` with `build-windows.sh` and runs `test-windows.sh` (`TIDAL_WINDOWS_HOST` is required), commits "Bump version to …", tags and pushes. Then it creates the GitHub release with `tidal-<version>-macos.tar.gz`, `tidal-<version>-linux-x86_64.tar.gz`, `tidal-<version>-linux-aarch64.tar.gz` and `tidal-<version>-windows-x86_64.zip` (binary, license, README each), and rewrites the `tidalswift-cli` formula in the Homebrew tap, a clone of [melgu/homebrew-tap](https://github.com/melgu/homebrew-tap) at `../homebrew-tap` (or `TIDAL_TAP_DIR`), with a download per platform, checked with `brew style`. The formula is generated whole by the script, so change it there, not in the tap. It refuses to run with uncommitted changes, off main, behind origin, or while `Package.swift` depends on a local package. Don't change `toolVersion` by hand; versions follow semantic versioning (`1.2.0`).

The tool depends on TidalSwiftLib by its GitHub URL, up to the next minor version, as the library is below 1.0.0 and a minor version can break its API. To work on the library at the same time, clone it next to this repo and run `swift package edit TidalSwiftLib --path ../TidalSwiftLib`, which builds against that folder without changing `Package.swift`. `swift package unedit TidalSwiftLib` switches back. After a library release, raise the requirement in `Package.swift` if needed and run `swift package update`.

There is no automated test suite. Test commands against a real account, and restore any playlists or favorites a test changes.

## Coding Style & Naming Conventions

Indent with tabs, one per level, never spaces. Xcode and many tools default to four spaces, so check new code. `.editorconfig` encodes this for editors that support it.
Types use `UpperCamelCase`; functions/properties use `lowerCamelCase`; file names match the primary type/feature.
Prefer `async/await` over callback-style APIs.
Never mess with indentation or whitespace on unrelated lines, but make sure that new or edited blocks have correct indentation.
Blank lines inside a type or function carry the indentation of the surrounding block (e.g. a single tab between two methods), they are not left empty. Only blank lines at the top level of a file are empty. Editors and tools tend to strip this whitespace, so check the diff of new or edited code for bare blank lines (`git diff | grep -n '^+$'`).
The target is nonisolated by default, with the upcoming features `InferIsolatedConformances` and `NonisolatedNonsendingByDefault`. Code that uses `Session` runs on the `@MainActor`.

## Commit & Pull Request Guidelines

Match the existing commit style: short, imperative, and specific (`Add install step to command line build script`).
Keep commits scoped to one logical change.
PRs should include:
- concise summary of user-visible/technical changes
- linked issue (if available)
- manual test notes

[CONTRIBUTING.md](CONTRIBUTING.md) has the rules for contributions from outside, including the AI policy. If you're an agent working for an outside contributor, tell them about it before preparing an issue or pull request: they have to disclose the use of AI, understand the change, review everything before it's posted, and test it themselves with a real Tidal account.

## Security & Configuration Tips

Do not add personal tokens, account data, or local secrets to commits, and don't paste account data from command output into issues or commits.
