// swift-tools-version: 6.2

import PackageDescription

let package = Package(
	name: "TidalSwiftCLI",
	platforms: [
		.macOS(.v14)
	],
	products: [
		.executable(name: "tidal", targets: ["tidal"])
	],
	dependencies: [
		.package(url: "https://github.com/melgu/TidalSwiftLib", .upToNextMinor(from: "0.5.3")),
		.package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
		.package(url: "https://github.com/modelcontextprotocol/swift-sdk", from: "0.12.1")
	],
	targets: [
		.executableTarget(
			name: "tidal",
			dependencies: [
				.product(name: "TidalSwiftLib", package: "TidalSwiftLib"),
				.product(name: "ArgumentParser", package: "swift-argument-parser"),
				// It doesn't build on Windows and has no stdio transport there
				.product(name: "MCP", package: "swift-sdk", condition: .when(platforms: [.macOS, .linux]))
			],
			swiftSettings: [
				.enableUpcomingFeature("InferIsolatedConformances"),
				.enableUpcomingFeature("NonisolatedNonsendingByDefault")
			]
		)
	]
)
