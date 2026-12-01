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
@testable import ScriptureTextThML

// LOCAL-ONLY (PocketSword plan D269): the ThML commentaries (in runs of forty verses, as the reader gives them) and every entry of
// the ThML dictionaries under `SCRIPTURE_DICT_DIR`, parsed and presented for each set of options, against what the parser gave for
// those options before they moved to `present` (hashes in `PRESENT_DIGESTS`, written by the last parse with options, 2026-12-01).

private let dictDirectory = ProcessInfo.processInfo.environment["SCRIPTURE_DICT_DIR"]

@Suite(.enabled(if: dictDirectory != nil && ProcessInfo.processInfo.environment["PRESENT_DIGESTS"] != nil,
                "set SCRIPTURE_DICT_DIR and PRESENT_DIGESTS to run the local dictionaries and commentaries"))
struct ParsedTextThMLCorpusTests {

    @Test func everyEntryPresentedIsWhatTheParserGave() throws {
        let files = try FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: try #require(dictDirectory)),
                                                                includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "jsonl" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        let cases = presentationCases()
        var total = 0, differing = 0, modules = 0
        for file in files {
            let line = try #require(String(contentsOf: file, encoding: .utf8).split(separator: "\n").first)
            let object = try #require(JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
            guard object["sourceType"] as? String == "ThML" else { continue }
            modules += 1
            let name = object["module"] as? String ?? file.lastPathComponent
            let digests = try #require(ModelDigests(suite: "thml", module: name))
            try #require(digests.hasStored, "no digests for \(name)")
            var counts = [Int](repeating: 0, count: cases.count)
            var first = [String?](repeating: nil, count: cases.count)
            func check(_ parsed: ParsedText, _ label: String) {
                for (c, item) in cases.enumerated() {
                    total += 1
                    if digests.matches(label + "|" + item.name, parsed.present(item.presentation)) != true {
                        counts[c] += 1
                        differing += 1
                        if first[c] == nil { first[c] = label }
                    }
                }
            }
            if file.lastPathComponent.hasSuffix(".com.jsonl") {
                let entries = try #require(object["entries"] as? [String])
                for chunk in stride(from: 0, to: entries.count, by: 40) {
                    let batch = entries[chunk..<min(chunk + 40, entries.count)].enumerated()
                        .map { ChapterEntries.Entry(verse: $0.offset + 1, text: $0.element) }
                    check(ThMLParser(options: .init(module: name), profile: .commentary).parse(batch), "entries \(chunk)…")
                }
            } else {
                let entries = try #require(object["entries"] as? [[String]])
                for pair in entries { check(ThMLParser(options: .init(module: name)).parse(pair[1]), pair[0]) }
            }
            for (c, item) in cases.enumerated() where counts[c] > 0 {
                print("PRESENT \(name) [\(item.name)]: \(counts[c]) differ; first \(first[c] ?? "")")
            }
        }
        print("PRESENT ThML total: \(differing) of \(total) differ, \(modules) modules")
        #expect(modules > 0)
        #expect(differing == 0)
    }
}
