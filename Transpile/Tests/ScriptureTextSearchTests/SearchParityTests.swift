// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest
import Foundation
import ScriptureText
import ScriptureTextUSFM
import ScriptureTextSearch

/// A USFM Bible's search index as Swift and as Kotlin (plan D95): three excerpts (KJV 2006 Genesis 1–3 and Psalm 119 with Strong's
/// numbers, BSB John 1 with Strong's numbers; public domain) read as one Bible from a folder, indexed, written and read back, and
/// searched every way the apps search: all words, any word, a phrase, a prefix, a part of a word, Strong's numbers, ranges. What each
/// search finds is compared with `expected_search.txt`, which the Swift run wrote.
final class SearchParityTests: XCTestCase {

    private static let files: [String] = ["usfm_kjv_gen", "usfm_kjv_psa", "usfm_bsb_jhn"]

    func testSearchMatchesSwift() throws {
        let actual = try results()
        let url = try XCTUnwrap(Bundle.module.url(forResource: "expected_search", withExtension: "txt"))
        let wanted = try String(contentsOf: url, encoding: .utf8)
        if actual != wanted {
            let a = actual.components(separatedBy: "\n")
            let w = wanted.components(separatedBy: "\n")
            var k = 0
            while k < a.count && k < w.count && a[k] == w[k] { k += 1 }
            print("DIFF search at line " + String(k))
            print("DIFF actual: " + (k < a.count ? a[k] : "<end>"))
            print("DIFF wanted: " + (k < w.count ? w[k] : "<end>"))
        }
        XCTAssertTrue(actual == wanted, "the search results differ from Swift's")
    }

    /// Every search, and what it found.
    private func results() throws -> String {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("search-parity-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        var i = 0
        while i < Self.files.count {
            let url = try XCTUnwrap(Bundle.module.url(forResource: Self.files[i], withExtension: "usfm"))
            let text = try String(contentsOf: url, encoding: .utf8)
            try text.write(to: folder.appendingPathComponent(String(i + 1) + "-" + Self.files[i] + ".usfm"), atomically: true, encoding: .utf8)
            i += 1
        }
        let bible = try USFMBible(folder: folder, name: "Parity")
        let built = USFMSearch.buildIndex(for: bible)
        let index = try XCTUnwrap(USFMSearch.storedIndex(for: bible), "the index is kept in the Bible's folder and read back")
        var out = "verses " + String(index.verses.count) + " terms " + String(index.termCount) + "\n"
        XCTAssertEqual(built.verses.count, index.verses.count)

        let queries: [(String, ScriptureSearchQuery, Set<Int>?)] = [
            ("all", ScriptureSearchQuery.typed("God created"), nil),
            ("all case", ScriptureSearchQuery.typed("GOD CREATED"), nil),
            ("any", ScriptureSearchQuery.typed("darkness waters", mode: .anyWord), nil),
            ("phrase", ScriptureSearchQuery.typed("in the beginning", mode: .exactPhrase), nil),
            ("quoted", ScriptureSearchQuery.typed("\"the Word\" God"), nil),
            ("prefix", ScriptureSearchQuery.typed("command", prefix: true), nil),
            ("part", ScriptureSearchQuery.typed("ommandm"), nil),
            ("strongs hebrew", ScriptureSearchQuery.typed("H0430", strongs: true), nil),
            ("strongs greek", ScriptureSearchQuery.typed("G3056", strongs: true), nil),
            ("strongs bare", ScriptureSearchQuery.typed("430", strongs: true), nil),
            ("old", ScriptureSearchQuery.typed("light"), USFMSearch.books(in: bible, testament: .old)),
            ("new", ScriptureSearchQuery.typed("light"), USFMSearch.books(in: bible, testament: .new)),
            ("book", ScriptureSearchQuery.typed("light"), USFMSearch.books(in: bible, book: "Psalms")),
            ("none", ScriptureSearchQuery.typed("zzzz"), nil),
        ]
        for (label, query, books) in queries {
            var line = label + ":"
            for hit in index.search(query, books: books) { line += " " + USFMSearch.reference(hit, in: bible) }
            out += line + "\n"
        }
        return out
    }

    #if !SKIP
    /// macOS only: writes the expected file next to the test, when asked (GENERATE_EXPECTED=1).
    func testGenerateSearchExpectedWhenAsked() throws {
        guard ProcessInfo.processInfo.environment["GENERATE_EXPECTED"] == "1" else { return }
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Resources")
        try results().write(to: folder.appendingPathComponent("expected_search.txt"), atomically: true, encoding: .utf8)
    }
    #endif
}
