// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

import Foundation
import XCTest
@testable import ScriptureText

/// Encoded text read into the model, on the Mac. The fixtures are the Kotlin parity tests' (`Transpile/Tests/ScriptureTextTests`,
/// where the same model is checked field for field in Swift and Kotlin); here, what the reader does with bytes it cannot read, and the
/// model's own invariants on what it reads.
final class EncodedTextTests: XCTestCase {

	private static let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
		.deletingLastPathComponent().appendingPathComponent("Transpile/Tests/ScriptureTextTests/Resources")

	private func fixture(_ name: String) throws -> Data {
		try Data(contentsOf: Self.fixtures.appendingPathComponent(name + ".ebtx"))
	}

	func testEveryFixtureDecodesInTheModelsOrder() throws {
		for name in ["chapter_basic", "psalm119_default", "psalm119_markers", "psalm119_lines", "tfg_matt1", "usfm_kjv_john3",
		             "usfm_roles"] {
			let text = try ScriptureText(encoded: try fixture(name))
			XCTAssertFalse(text.text.isEmpty, name)
			XCTAssertTrue(ScriptureText.isOrdered(text.spans), name)
			let length = text.text.utf16.count
			for span in text.spans { XCTAssertLessThanOrEqual(span.start + span.length, length, name) }
			for verse in text.verses { XCTAssertLessThanOrEqual(verse.start + verse.length, length, name) }
			for word in text.words { XCTAssertLessThanOrEqual(word.start + word.length, length, name) }
			for case .footnote(let id) in text.spans.map(\.attribute) {
				XCTAssertTrue(text.notes.contains { $0.id == id }, "\(name): note \(id)")
			}
		}
	}

	func testTheInventedChapterHasOneOfEverything() throws {
		let text = try ScriptureText(encoded: try fixture("chapter_basic"))
		XCTAssertNil(text.identity)
		XCTAssertEqual(text.verses.map(\.verse), [1, 2, 3, 4, 5])
		XCTAssertEqual(text.notes.map(\.text), ["A footnote."])
		let attributes = text.spans.map(\.attribute)
		XCTAssertTrue(attributes.contains(.strongs(StrongsNumber(language: .hebrew, number: 7225))))
		XCTAssertTrue(attributes.contains(.morph(MorphologyCode(scheme: .robinson, code: "HNC"))))
		XCTAssertTrue(attributes.contains(.redLetter))
		XCTAssertTrue(attributes.contains(.small))
		XCTAssertTrue(attributes.contains(.bold))
		XCTAssertTrue(attributes.contains(.italic))
		XCTAssertTrue(attributes.contains(.link(target: "osis:John.3.16")))
		XCTAssertTrue(attributes.contains(.block(.q1)))
		XCTAssertTrue(text.text.contains("\u{1D50A}"))
	}

	func testUSFMHasItsIdentityAndCrossReferences() throws {
		let text = try ScriptureText(encoded: try fixture("usfm_kjv_john3"))
		XCTAssertEqual(text.identity?.work, "eng-kjv2006")
		XCTAssertEqual(text.identity?.book, "John")
		XCTAssertEqual(text.identity?.chapter, 3)
		XCTAssertEqual(text.verses.count, 36)
		XCTAssertTrue(text.spans.contains { if case .word(let data) = $0.attribute { return !data.strongs.isEmpty } else { return false } })
	}

	func testWhatIsNotEncodedTextThrows() throws {
		let good = try fixture("chapter_basic")
		XCTAssertThrowsError(try ScriptureText(encoded: Data())) { XCTAssertTrue("\($0)".contains("not encoded text")) }
		XCTAssertThrowsError(try ScriptureText(encoded: Data("EBTX".utf8)))
		var earlier = good
		earlier[4] = 1
		XCTAssertThrowsError(try ScriptureText(encoded: earlier)) { XCTAssertTrue("\($0)".contains("version 1")) }
		var later = good
		later[4] = 3
		XCTAssertThrowsError(try ScriptureText(encoded: later)) { XCTAssertTrue("\($0)".contains("version 3")) }
		// cut anywhere, it throws rather than read past the end
		for cut in stride(from: 16, to: good.count, by: 7) {
			XCTAssertThrowsError(try ScriptureText(encoded: good.prefix(cut)), "cut at \(cut)")
		}
		// a span of a kind this reader does not know is left out; its text stays
		let text = try ScriptureText(encoded: good)
		var unknown = good
		let spans = try XCTUnwrap(sectionOffset(good, id: 2))
		let count = Int(good[spans]) | Int(good[spans + 1]) << 8
		let kinds = spans + 4 + 12 * count
		unknown[kinds] = 99
		unknown[kinds + 1] = 0
		let read = try ScriptureText(encoded: unknown)
		XCTAssertEqual(read.text, text.text)
		XCTAssertEqual(read.spans.count, text.spans.count - 1)
	}

	/// Where a section starts, from the section table.
	private func sectionOffset(_ data: Data, id: Int) -> Int? {
		let u32 = { (at: Int) in Int(data[at]) | Int(data[at + 1]) << 8 | Int(data[at + 2]) << 16 | Int(data[at + 3]) << 24 }
		for i in 0..<u32(8) where u32(16 + 12 * i) == id { return u32(16 + 12 * i + 4) }
		return nil
	}
}
