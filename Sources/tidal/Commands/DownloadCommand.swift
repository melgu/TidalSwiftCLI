//
//  DownloadCommand.swift
//  TidalSwiftCLI
//
//  Created by Melvin Gundlach on 31.10.26.
//  Copyright © 2026 Melvin Gundlach. All rights reserved.
//

import ArgumentParser
import Foundation
import TidalSwiftLib

/// Named apart from the library's `Download`
struct DownloadCommand: AsyncParsableCommand {
	static let configuration = CommandConfiguration(
		commandName: "download",
		abstract: "Download a track, album, artist, playlist or video.",
		discussion: """
			Tracks come in the best quality the logins get: Max (FLAC up to 24 bit / 192 kHz) with the Hi-Res login, \
			High (FLAC 16 bit / 44.1 kHz) otherwise, see `tidal login`. Dolby Atmos needs the Dolby Atmos login. \
			Albums and playlists get a folder of their own, artists one per album. \
			Existing files are skipped, so running a download again continues it or adds what's new. \
			This goes by the file name, so use --overwrite to get the same tracks in another quality.
			"""
	)
	
	@Argument(help: "A link, playlist UUID or ID.")
	var item: String
	
	@Option(name: [.customLong("type"), .short], help: "What the ID is, if not a link.")
	var type: ItemKind?
	
	@Option(name: [.customLong("quality"), .short], help: ArgumentHelp("Stereo quality: \(DownloadQuality.summary)"))
	var quality: DownloadQuality = .max
	
	@Flag(help: "Download Dolby Atmos instead of stereo where available.")
	var atmos = false
	
	@Flag(help: "Replace existing files instead of skipping them.")
	var overwrite = false
	
	@Option(name: [.customLong("out"), .short], help: "Folder to download into. Defaults to the current folder.", completion: .directory)
	var out: String?
	
	@OptionGroup var output: OutputOptions
	
	@MainActor
	func run() async throws {
		let session = try loggedInSession()
		let link = try TidalLink(reference: item, kind: type)
		
		let destination = try downloadFolder(path: out, fallback: .currentDirectory())
		let options = DownloadOptions(audioQuality: quality.audioQuality, preferDolbyAtmos: atmos, destination: destination, existingFiles: overwrite ? .overwrite : .skip)
		
		let warnings = downloadWarnings(session: session, options: options)
		for warning in warnings {
			printToStderr("Warning: \(warning)")
		}
		
		var summary = try await download(session: session, link: link, options: options) { step in
			printToStderr(step)
		}
		for warning in summary.warnings {
			printToStderr("Warning: \(warning)")
		}
		summary.warnings = warnings + summary.warnings
		
		if output.json {
			try printJSON(summary)
		} else {
			func items(_ count: Int) -> String {
				count == 1 ? "1 item" : "\(count) items"
			}
			if summary.downloadedItems > 0 || summary.skippedItems == 0 {
				print("Downloaded \(items(summary.downloadedItems)) to \(summary.destination)")
			}
			if summary.skippedItems > 0 {
				print("Skipped \(items(summary.skippedItems)) already in \(summary.destination), use --overwrite to replace existing files")
			}
			for failure in summary.failures {
				print("Failed: \(failure.kind.rawValue) \(failure.title): \(failure.reason)")
			}
		}
		if !summary.failures.isEmpty {
			throw ExitCode.failure
		}
	}
}
