// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import ScriptureText
import ScriptureTextTestSupport
@testable import ScriptureTextUSFM

// LOCAL-ONLY (PocketSword plan D269): every chapter of every USFM Bible under `SCRIPTURE_USFM_DIR` (each folder of book files
// one Bible; folders without USFM files are passed over) parsed and presented for each set of options, against what the parser gave
// for those options before they moved to `present` (hashes in `PRESENT_DIGESTS`, written by the last parse with options,
// 2026-12-01).

private let usfmDirectory = ProcessInfo.processInfo.environment["SCRIPTURE_USFM_DIR"]

@Suite(.enabled(if: usfmDirectory != nil, "set SCRIPTURE_USFM_DIR (and PRESENT_DIGESTS) to run the local USFM Bibles"))
struct ParsedTextUSFMCorpusTests {

    /// `PRESENT_DEBUG=Folder:BOOK:chapter:offset`: the chapter parsed once around the offset of the full text, each gate in
    /// [kind|…] brackets, and its USFM.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["PRESENT_DEBUG"] != nil))
    func showAChapterParsedOnce() throws {
        let parts = (ProcessInfo.processInfo.environment["PRESENT_DEBUG"] ?? "").split(separator: ":").map(String.init)
        try #require(parts.count == 4)
        let folder = URL(fileURLWithPath: try #require(usfmDirectory)).appendingPathComponent(parts[0])
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        var found: USFMBook?
        for file in files where ["usfm", "sfm"].contains(file.pathExtension.lowercased()) {
            if let text = try? String(contentsOf: file, encoding: .utf8), let book = USFMBook(text), book.code == parts[1] { found = book }
        }
        let book = try #require(found)
        let chapter = try #require(Int(parts[2]))
        let parsed = try #require(USFMParser().parse(book, chapter: chapter))
        let units = CodePoints.utf16(parsed.full.text)
        let center = try #require(Int(parts[3]))
        var out = ""
        var k = max(0, center - 200)
        while k < min(units.count, center + 200) {
            for gate in parsed.gates where gate.start == k { out += "[\(gate.kind)|" }
            out += CodePoints.fromUTF16([units[k]])
            for gate in parsed.gates where gate.start + gate.length == k + 1 { out += "]" }
            k += 1
        }
        print("FULL: " + out.replacingOccurrences(of: "\n", with: "⏎").replacingOccurrences(of: "\u{2060}", with: "⁀"))
        print("USFM: " + (book.chapterTexts[chapter] ?? "").prefix(1500))
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["PRESENT_DIGESTS"] != nil))
    func everyChapterPresentedIsWhatTheParserGave() throws {
        let root = URL(fileURLWithPath: try #require(usfmDirectory))
        let folders = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { $0.hasDirectoryPath }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        let cases = presentationCases()
        var total = 0, differing = 0, bibles = 0
        for folder in folders {
            let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                .filter { ["usfm", "sfm"].contains($0.pathExtension.lowercased()) }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            guard !files.isEmpty else { continue }
            bibles += 1
            let digests = try #require(ModelDigests(suite: "usfm", module: folder.lastPathComponent))
            try #require(digests.hasStored, "no digests for \(folder.lastPathComponent)")
            var counts = [Int](repeating: 0, count: cases.count)
            var first = [String?](repeating: nil, count: cases.count)
            var chapters = 0
            for file in files {
                guard let text = try? String(contentsOf: file, encoding: .utf8), let book = USFMBook(text) else { continue }
                for number in book.chapters {
                    guard let parsed = USFMParser().parse(book, chapter: number) else { continue }
                    chapters += 1
                    for (c, item) in cases.enumerated() {
                        total += 1
                        if digests.matches("\(book.code) \(number)|\(item.name)", parsed.present(item.presentation)) != true {
                            counts[c] += 1
                            differing += 1
                            if first[c] == nil { first[c] = "\(book.code) \(number)" }
                        }
                    }
                }
            }
            for (c, item) in cases.enumerated() where counts[c] > 0 {
                print("PRESENT \(folder.lastPathComponent) [\(item.name)]: \(counts[c]) of \(chapters) chapters differ; first \(first[c] ?? "")")
            }
        }
        print("PRESENT USFM total: \(differing) of \(total) differ, \(bibles) Bibles")
        #expect(bibles > 0)
        #expect(differing == 0)
    }
}
