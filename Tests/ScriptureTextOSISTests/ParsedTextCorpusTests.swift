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
@testable import ScriptureTextOSIS

// LOCAL-ONLY (PocketSword plan D269): every chapter of the local corpus parsed and presented for each set of options, against what
// the parser gave for those options before they moved to `present` (hashes in `PRESENT_DIGESTS`, written by the last parse with
// options, 2026-12-01). `SCRIPTURE_CORPUS_DIR` as for `OSISCorpusTests`.

private let corpusDirectory: String? = ProcessInfo.processInfo.environment["SCRIPTURE_CORPUS_DIR"]

@Suite(.enabled(if: corpusDirectory != nil, "set SCRIPTURE_CORPUS_DIR to run the local corpus"))
struct ParsedTextCorpusTests {

    private func chapters(in file: URL) throws -> [[OSISParser.VerseEntry]] {
        var result: [[OSISParser.VerseEntry]] = []
        for line in try Data(contentsOf: file).split(separator: UInt8(ascii: "\n")) {
            guard let object = try JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                  let rows = object["entries"] as? [[Any]] else { continue }
            result.append(rows.compactMap { row in
                guard row.count == 2, let verse = row[0] as? Int, let osis = row[1] as? String else { return nil }
                return OSISParser.VerseEntry(verse: verse, osis: osis)
            })
        }
        return result
    }

    /// `PRESENT_DEBUG=Module:chapter:offset`: the text parsed once around the offset, each gate in [kind|…] brackets, and the
    /// raw OSIS of the chapter's entries near it.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["PRESENT_DEBUG"] != nil))
    func showAChapterParsedOnce() throws {
        let parts = (ProcessInfo.processInfo.environment["PRESENT_DEBUG"] ?? "").split(separator: ":").map(String.init)
        try #require(parts.count == 3)
        let file = URL(fileURLWithPath: try #require(corpusDirectory)).appendingPathComponent(parts[0] + ".jsonl")
        let entries = try chapters(in: file)[try #require(Int(parts[1]))]
        let parsed = OSISParser().parse(entries)
        let units = CodePoints.utf16(parsed.full.text)
        let center = try #require(Int(parts[2]))
        var out = ""
        var k = max(0, center - 150)
        while k < min(units.count, center + 150) {
            for gate in parsed.gates where gate.start == k { out += "[\(gate.kind)|" }
            out += CodePoints.fromUTF16([units[k]])
            for gate in parsed.gates where gate.start + gate.length == k + 1 { out += "]" }
            k += 1
        }
        print("FULL: " + out.replacingOccurrences(of: "\n", with: "⏎").replacingOccurrences(of: "\u{2060}", with: "⁀"))
        print("VERSE BREAKS near: \(parsed.verseBreaks.filter { abs($0 - center) < 150 })")
        for entry in entries { print("OSIS \(entry.verse): \(entry.osis.prefix(400))") }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["PRESENT_DIGESTS"] != nil))
    func everyChapterPresentedIsWhatTheParserGave() throws {
        let directory = URL(fileURLWithPath: try #require(corpusDirectory))
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "jsonl" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        let cases = presentationCases()
        var total = 0, differing = 0
        for file in files {
            let module = file.deletingPathExtension().lastPathComponent
            let all = try chapters(in: file)
            let digests = try #require(ModelDigests(suite: "osis", module: module))
            try #require(digests.hasStored, "no digests for \(module)")
            var counts = [Int](repeating: 0, count: cases.count)
            var first = [String?](repeating: nil, count: cases.count)
            for (index, entries) in all.enumerated() {
                let parsed = OSISParser().parse(entries)
                for (c, item) in cases.enumerated() {
                    total += 1
                    if digests.matches("\(index)|\(item.name)", parsed.present(item.presentation)) != true {
                        counts[c] += 1
                        differing += 1
                        if first[c] == nil { first[c] = "chapter \(index)" }
                    }
                }
            }
            for (c, item) in cases.enumerated() where counts[c] > 0 {
                print("PRESENT \(module) [\(item.name)]: \(counts[c]) of \(all.count) chapters differ; first \(first[c] ?? "")")
            }
        }
        print("PRESENT total: \(differing) of \(total) differ")
        #expect(differing == 0)
    }
}
