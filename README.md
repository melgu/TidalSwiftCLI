# TidalSwiftCLI

`tidal`, a command line tool for Tidal: search, artist releases, new releases of your favorite artists, playlists and their folders, favorites, backup and restore of your account, and downloads. It also runs as an MCP server, so AI assistants can use your Tidal account. Built on [TidalSwiftLib](https://github.com/melgu/TidalSwiftLib), the library behind the [TidalSwift](https://github.com/melgu/TidalSwift) app.

Requires macOS 15, Linux on x86_64 or ARM, any distribution, or Windows 10 or 11 on x86_64. See [Linux](#linux) and [Windows](#windows) for what differs there.



## Installation

With [Homebrew](https://brew.sh):

```sh
brew install melgu/tap/tidalswift-cli
```

This installs `tidal` with completion for zsh, bash and fish, for Apple silicon and Intel Macs, and on Linux for x86_64 and ARM, as [Homebrew runs on Linux](https://docs.brew.sh/Homebrew-on-Linux) too.

On macOS 14, use tidal 1.5.0, the last version for it: an installation with Homebrew stays on 1.5.0, and without one, download `tidal-1.5.0-macos.tar.gz` from the [1.5.0 release](https://github.com/melgu/TidalSwiftCLI/releases/tag/1.5.0) and put `tidal` somewhere in your `PATH`.

On Linux without Homebrew, download `tidal-<version>-linux-x86_64.tar.gz` or `tidal-<version>-linux-aarch64.tar.gz` from the [latest release](https://github.com/melgu/TidalSwiftCLI/releases/latest) and put `tidal` somewhere in your `PATH`:

```sh
tar -xzf tidal-*-linux-x86_64.tar.gz
install -m 755 tidal-*/tidal ~/.local/bin/
```

`tidal --generate-completion-script bash` (or `zsh`, `fish`) prints the completion script for your shell.

On Windows, download `tidal-<version>-windows-x86_64.zip` from the [latest release](https://github.com/melgu/TidalSwiftCLI/releases/latest), unpack it and put `tidal.exe` in a folder in your `Path`, e.g. in PowerShell:

```powershell
Expand-Archive tidal-*-windows-x86_64.zip -DestinationPath $env:TEMP\tidal
New-Item -ItemType Directory -Force $env:LOCALAPPDATA\Programs\tidal
Move-Item $env:TEMP\tidal\tidal-*\tidal.exe $env:LOCALAPPDATA\Programs\tidal\
[Environment]::SetEnvironmentVariable("Path", [Environment]::GetEnvironmentVariable("Path", "User") + ";$env:LOCALAPPDATA\Programs\tidal", "User")
```

Open a new terminal afterwards, so it sees the new `Path`.

Or build it from source on a Mac with Swift 6.2.3 or later:

```sh
git clone https://github.com/melgu/TidalSwiftCLI
cd TidalSwiftCLI
./build.sh install
```

This installs `tidal` to `/usr/local/bin` and its zsh completion to `/usr/local/share/zsh/site-functions`. `build.sh` signs the binary with an "Apple Development" certificate, so the Keychain remembers its access to the login. `./build-linux.sh` builds the Linux binaries on a Mac, in a container with Apple's `container` tool or Docker. `./build-windows.sh` builds the Windows binary on a Windows PC with Swift over SSH.



## Usage

```sh
tidal login                       # asks which login: Dolby Atmos or Hi-Res
tidal login --atmos               # Dolby Atmos login: approve this device in the browser
tidal login --hi-res              # Hi-Res login: log in in the browser, paste the error page's address
tidal search "Jacob Collier"
tidal artist https://tidal.com/browse/artist/123456 --type eps-and-singles
tidal new-releases --include-eps-and-singles
tidal playlists list
tidal playlists export <playlist> --out roadtrip.json
tidal playlists import roadtrip.json                                    # as a new playlist
tidal playlists import roadtrip.json --into <playlist> --override       # replaces its items
tidal folders create Roadtrips
tidal folders move <playlist> --into Roadtrips                          # folders are given by ID or name
tidal favorites add https://tidal.com/browse/album/123456
tidal backup create --out tidal-backup.json                             # see Backup & Restore below
tidal download https://tidal.com/browse/album/123456
```

Items are given as Tidal links or IDs. Most commands take `--json` for output that other tools can read. `tidal help <command>` shows all options.

The two logins get different qualities. The Dolby Atmos login gets High (FLAC 16 bit / 44.1 kHz) and Dolby Atmos, the Hi-Res login Low, High and Max (FLAC up to 24 bit / 192 kHz), but no Dolby Atmos. Log in with both to get everything: downloads then take each from the login that gets it.

Downloads skip files that already exist, so running one again continues it, or adds what's new in a playlist. This goes by the file name, whatever the quality of the file. `--overwrite` replaces existing files instead.



## Backup & Restore

`tidal backup create` saves your favorite tracks, videos, albums, artists, playlists and mixes, all your own playlists with their items and whether they're public, the folders of your playlists, and the artists, tracks and videos you blocked to one JSON file. `tidal backup restore` brings them back, also into another account:

```sh
tidal backup create --out tidal-backup.json
tidal backup restore tidal-backup.json --dry-run                        # shows what would change
tidal backup restore tidal-backup.json                                  # adds what's missing
tidal backup restore tidal-backup.json --override                       # also removes, replaces and moves
tidal backup restore tidal-backup.json --override --delete              # also deletes playlists and folders not in the backup
```

- Without `--override`, a restore only adds: missing favorites, missing playlists, the items a playlist is missing, at its end, missing folders and missing blocks. Playlists and folders at the root are put into their folder.
- `--override` makes the account match the backup. It removes favorites the backup doesn't have, replaces the title, description, visibility and items of playlists that differ, renames folders, moves folders and playlists to where the backup has them, and unblocks what the backup doesn't block. Playlists and folders the backup doesn't have are kept, unless `--delete` is given, which moves the contents of a deleted folder to the root. It asks before removing anything, or takes `--yes`.
- Playlists are found by their UUID, or else by their title if only one playlist has it, and folders by their ID or their name within their parent, so restoring twice doesn't create them twice.
- Favorites get the date they were added before. Mixes keep their order, but get the date of the restore, as Tidal can't set theirs.
- Tracks whose ID Tidal no longer knows are replaced by another track of the same recording, found by their ISRC. What can't be found is listed as missing.
- If Tidal rejects a change, the restore stops. Restoring again continues with what is still missing.

Single playlists can be exported and imported the same way with `tidal playlists export` and `tidal playlists import`.



## MCP Server

`tidal mcp` runs an MCP server on stdin and stdout with tools for search, releases, playlists and their folders, favorites, backups and downloads. If the account isn't logged in yet, it asks the client to show the login link. To add it to Claude Code for all projects:

```sh
claude mcp add -s user tidal -- tidal mcp
```

Other clients take the command `tidal` with the argument `mcp`.



## Linux

The Linux binaries are linked statically, so they need nothing from the distribution. A few things differ from macOS:

- **Login:** Without a keychain, the login is saved in `~/.config/de.melgu.TidalSwift.cli` (or under `$XDG_CONFIG_HOME`), in files only your user can read. They aren't encrypted, so anyone with access to your user account can use your Tidal login.
- **Videos:** With [ffmpeg](https://ffmpeg.org) installed, videos become MP4 files with tags and cover, as on macOS. Without it, they're saved as the MPEG transport stream (`.ts`) Tidal sends, without tags, and the download says so. Install it with your package manager, e.g. `sudo apt install ffmpeg`, or `brew install ffmpeg`.
- **openSUSE:** `tidal` finds the certificates for HTTPS where most distributions keep them, but not where openSUSE does. Link them there once, or every request fails:

  ```sh
  sudo ln -s /etc/ssl/ca-bundle.pem /etc/ssl/cert.pem
  ```



## Windows

`tidal.exe` has the Swift runtime built in. It only needs the Microsoft Visual C++ Redistributable, which nearly every Windows has already; if `tidal` doesn't start for a missing `VCRUNTIME140.dll`, install it with `winget install Microsoft.VCRedist.2015+.x64`. A few things differ from macOS:

- **MCP server:** There's no `tidal mcp` on Windows yet, as the MCP library it uses doesn't support Windows.
- **Login:** The login is saved in `%LOCALAPPDATA%\de.melgu.TidalSwift.cli`, encrypted for your Windows user, so other users of the PC can't read it, but programs you run can.
- **Videos:** With [ffmpeg](https://ffmpeg.org) in your `Path`, videos become MP4 files with tags and cover, as on macOS. Without it, they're saved as the MPEG transport stream (`.ts`) Tidal sends, without tags. Install it with `winget install Gyan.FFmpeg`.
- **File names:** Characters Windows doesn't allow in file names, like `:` or `?`, become `_`.
- **Completion:** Windows has no shell `tidal` generates completion for.



## Contributing

Please read the [contribution guidelines](CONTRIBUTING.md) before opening an issue or pull request. They include the policy on the use of AI.



## License

TidalSwiftCLI is licensed under the [GNU General Public License v3.0](LICENSE).
