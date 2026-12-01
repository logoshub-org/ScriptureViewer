// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import ScriptureText
import ScriptureTextOSIS
import ScriptureTextTestSupport
@testable import ScriptureTextGBF

// LOCAL-ONLY (PocketSword plan D269): every entry of the GBF modules in hand (`SCRIPTURE_GBF_DIR`, from `export_gbf.py`), in runs
// of thirty read as verses 1 to 30, parsed and presented for each set of options, against what the parser gave for those options
// before they moved to `present` (hashes in `PRESENT_DIGESTS`, written by the last parse with options, 2026-12-01). The
// commentaries (RawCom: DTN, TFG) show a verse per line whatever the reader chose: they were parsed with it, and are presented
// here with the reader's own choice, which their parse now ignores.

private let gbfDirectory = ProcessInfo.processInfo.environment["SCRIPTURE_GBF_DIR"]

@Suite(.enabled(if: gbfDirectory != nil && ProcessInfo.processInfo.environment["PRESENT_DIGESTS"] != nil,
                "set SCRIPTURE_GBF_DIR and PRESENT_DIGESTS to run the local GBF modules"))
struct ParsedTextGBFCorpusTests {

    @Test func everyRunPresentedIsWhatTheParserGave() throws {
        let dir = URL(fileURLWithPath: try #require(gbfDirectory))
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasSuffix(".gbf.jsonl") }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        let cases = presentationCases()
        var total = 0, differing = 0
        for file in files {
            let line = try #require(String(contentsOf: file, encoding: .utf8).split(separator: "\n").first)
            let json = try #require(JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
            let entries = try #require(json["entries"] as? [String])
            let commentary = (json["driver"] as? String ?? "").hasSuffix("Com")
            let profile: ScriptureContentProfile = commentary ? .commentary : .chapter
            let digests = try #require(ModelDigests(suite: "gbf", module: file.lastPathComponent))
            try #require(digests.hasStored, "no digests for \(file.lastPathComponent)")
            var counts = [Int](repeating: 0, count: cases.count)
            var first = [String?](repeating: nil, count: cases.count)
            var runs = 0
            var start = 0
            while start < entries.count {
                var run: [ChapterEntries.Entry] = []
                var k = start
                while k < entries.count && k < start + 30 {
                    run.append(ChapterEntries.Entry(verse: k - start + 1, text: entries[k]))
                    k += 1
                }
                let parsed = GBFParser(profile: profile).parse(run)
                runs += 1
                for (c, item) in cases.enumerated() {
                    total += 1
                    if digests.matches("\(start)|\(item.name)", parsed.present(item.presentation)) != true {
                        counts[c] += 1
                        differing += 1
                        if first[c] == nil { first[c] = "entries \(start)…" }
                    }
                }
                start += 30
            }
            for (c, item) in cases.enumerated() where counts[c] > 0 {
                print("PRESENT \(file.lastPathComponent) [\(item.name)]: \(counts[c]) of \(runs) runs differ; first \(first[c] ?? "")")
            }
        }
        print("PRESENT GBF total: \(differing) of \(total) differ")
        #expect(differing == 0)
    }
}
