// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

import Foundation
import XCTest

/// What keeps the package what it says it is. They read the package's own sources, so they run wherever the package is built.
final class PackageGuardTests: XCTestCase {

	/// The package folder: this file is Tests/PackageGuardTests/PackageGuardTests.swift.
	private let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

	private func swiftFiles(in folder: String) throws -> [URL] {
		let directory = root.appendingPathComponent(folder)
		let enumerator = try XCTUnwrap(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil), folder)
		return enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
	}

	/// What a host needs is `public`; the rest is `package` or internal. This keeps the package's surface from growing unnoticed. If a
	/// change needs more of it, raise the number here on purpose, in the same commit.
	/// (Until 0.6.0 two counts: the viewer's, 64 at the end, and the package's with its model, 418 at the end. In 0.7.0 the model left for
	/// eBiblia's and the contract joined the viewer's target, so there is one count: 164, the viewer and its contract.)
	func testThePackagesPublicSurfaceHasNotGrown() throws {
		XCTAssertLessThanOrEqual(try publicDeclarations(in: "Sources"), 164)
	}

	/// The lines that declare something `public`, comments aside.
	private func publicDeclarations(in folder: String) throws -> Int {
		var count = 0
		for file in try swiftFiles(in: folder) {
			for line in try String(contentsOf: file, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false) {
				let trimmed = line.trimmingCharacters(in: .whitespaces)
				guard !trimmed.hasPrefix("//") else { continue }
				if trimmed.range(of: #"^(@[A-Za-z_]+(\([^)]*\))?\s+)*(nonisolated\(unsafe\)\s+)?public "#, options: .regularExpression) != nil { count += 1 }
			}
		}
		return count
	}

	/// Every source file is Apache-2.0 (0.3.3 also embedded SIL's versification files, MIT; they left with the parsers), and uses no
	/// defaults, no notification and none of the app's or the old engine's classes: those belong to the host. The text model is eBiblia's
	/// (0.7.0), the one library the package depends on. The compiler already stops the package importing an app; this catches the names
	/// that would sneak in through a string.
	func testEverySourceIsApacheAndTouchesNoHostThings() throws {
		let names = ["UserDefaults", "NotificationCenter", "SwordRawChapterReader", "SwordLibrary", "PSModuleController", "NSUserDefaults"]
		let otherLicences: [String: String] = [:]
		var checked = 0
		for file in try swiftFiles(in: "Sources") {
			let source = try String(contentsOf: file, encoding: .utf8)
			let header = otherLicences[file.lastPathComponent] ?? "// SPDX-License-Identifier: Apache-2.0"
			XCTAssertTrue(source.hasPrefix(header), "\(file.lastPathComponent) lacks the \(header.dropFirst(28)) header")
			let code = source.split(separator: "\n", omittingEmptySubsequences: false)
				.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
			for name in names { XCTAssertFalse(code.contains(name), "\(file.lastPathComponent) uses \(name)") }
			checked += 1
		}
		XCTAssertGreaterThan(checked, 5)   // 25 in 0.4.0, 8 in 0.7.0
	}
}
