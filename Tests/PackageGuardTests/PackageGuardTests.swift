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

	/// What a host needs is `public`; the rest is `package` or internal. This keeps the viewer's surface from growing unnoticed. If a
	/// change needs more of it, raise the number here on purpose, in the same commit.
	/// (88 with the old UIKit container, 75 once it went, 56 once the book navigator and the app hooks left, 57 with `frameOfVerse`,
	/// 63 with the Android branch of `ScriptureViewer` and the macOS placeholder: each a struct, an initialiser and a body, the same view
	/// under `#if SKIP` and on macOS; 64 with `frameOfSelection`, for a host's own selection menu; 65 with `scrollViewDidEndDecelerating`, a
	/// delegate method, so the end of a scroll offers the host's menu again, 0.3.3; 64 with
	/// `setSearchMarks` in place of the two calls that looked for words, 0.6.0.)
	func testTheViewersPublicSurfaceHasNotGrown() throws {
		XCTAssertLessThanOrEqual(try publicDeclarations(in: "Sources/ScriptureViewer"), 64)
	}

	/// The same for the whole package: the viewer, its SwiftUI wrapper and the model. 811 in 0.3.3, with the parsers, the module source,
	/// the versifications and the search; 465 in 0.4.0, when they moved to the host's library and the package reads encoded text; 478 in
	/// 0.4.1, with JSON on both platforms (`init(json:)`, `json()`, and the hand-written Codable of the text, its notes and spans, and
	/// the lexical values) and `validationProblems()`, for a provider of text; 482 in 0.5.0, with the style sheet's `superscript`,
	/// `rubyScale` and `defaultSuperscript`, and `ParagraphRole.named` (a role by its name, old names included); 483 in 0.5.1, with
	/// `CopiedText.takesInVerseNumber` (the reference line only above copied text with a verse number); 418 in 0.6.0, when a
	/// search's marks became ranges the host gives (`ScriptureHighlights.Mark`) and the looking for words and Strong's numbers went, and with them
	/// the verse mappings, the list of books, the book navigator's rules, `ScriptureDisplayOptions` and the SkipUI wrapper, which no host used
	/// or which were the host's own.
	func testThePackagesPublicSurfaceHasNotGrown() throws {
		XCTAssertLessThanOrEqual(try publicDeclarations(in: "Sources"), 418)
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

	/// Every source file is Apache-2.0 (0.3.3 also embedded SIL's versification files, MIT; they left with the parsers), and uses no engine, no
	/// defaults and no notification: those belong to the host. The compiler already stops the package importing an app; this catches the
	/// names that would sneak in through a string.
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
		XCTAssertGreaterThan(checked, 15)   // 25 in 0.4.0
	}
}
