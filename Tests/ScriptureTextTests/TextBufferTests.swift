// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import ScriptureText

/// The parsers' growing text: offsets are UTF-16 code units whatever the text holds, and asking for the end of the text costs the
/// same however long it has grown (it once walked from the start once the text held anything but ASCII; PocketSword plan D268).
@Suite("TextBuffer")
struct TextBufferTests {

    @Test func offsetsAreUTF16UnitsWithGreekHebrewAndSurrogatePairs() {
        let buffer = TextBuffer()
        buffer.append("λόγος ")
        buffer.append("בְּרֵאשִׁית")
        buffer.append(" 𝔊 end\n\n")
        let whole = "λόγος בְּרֵאשִׁית 𝔊 end\n\n"
        #expect(buffer.text == whole)
        #expect(buffer.length == whole.utf16.count)
        #expect(buffer.unit(at: 0) == Int(whole.utf16.first!))
        #expect(buffer.unit(at: buffer.length) == nil && buffer.unit(at: -1) == nil)
        #expect(buffer.lastUnit == 0x0A)
        #expect(buffer.hasSuffix("end\n\n") && !buffer.hasSuffix("x\n\n"))
        let start = whole.utf16.count - "𝔊 end\n\n".utf16.count
        #expect(buffer.substring(from: start, to: start + 2) == "𝔊", "a pair of surrogates comes back as its character")
        #expect(buffer.substring(from: -5, to: 3) == "λόγ", "clamped to the text")
        #expect(buffer.dropTrailingASCII(where: { $0 == 0x0A }) == 2)
        #expect(buffer.text == "λόγος בְּרֵאשִׁית 𝔊 end")
        #expect(buffer.dropTrailingASCII(where: { _ in true }) == 4, "stops at the first unit that is not ASCII")
        #expect(buffer.text == "λόγος בְּרֵאשִׁית 𝔊")
    }

    /// Eight times the appends, each followed by a look at the end of the text as the parsers do, take about eight times as long,
    /// not 64. A ratio holds on any machine where a fixed time limit would not.
    @Test func lookingAtTheEndCostsTheSameHoweverLongTheTextIs() {
        func run(_ pieces: Int) -> Double {
            var best = Double.infinity
            for _ in 0..<3 {
                let start = Date()
                let buffer = TextBuffer()
                var ends = 0
                for k in 0..<pieces {
                    buffer.append(k % 2 == 0 ? "λόγος " : "word ")
                    if buffer.lastUnit == 0x20 { ends += 1 }
                    if buffer.hasSuffix("\n\n") { ends += 1 }
                }
                #expect(ends == pieces)
                best = min(best, Date().timeIntervalSince(start))
            }
            return best
        }
        let single = run(4_000)
        let longer = run(32_000)
        #expect(longer / single < 16, "eight times the text took \(longer / single) times as long")
    }
}
