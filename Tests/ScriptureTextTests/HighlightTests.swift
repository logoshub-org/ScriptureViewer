// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

import Foundation
import Testing
@testable import ScriptureText

@Suite("Highlights")
struct HighlightTests {

    // "1In the beginning<H430> God\n2And the Earth" with markers laid over the numbers and the Strong's token.
    private func sample() -> ScriptureText {
        let text = "1In the beginning<H430> God\n2And the Earth"
        let second = text.utf16.count - "2And the Earth".utf16.count
        return ScriptureText(
            text: text,
            spans: [.init(start: 0, length: 1, attribute: .verseNumber(1)),
                    .init(start: 17, length: 6, attribute: .strongs(StrongsNumber.parse("strong:H0430")!)),
                    .init(start: second, length: 1, attribute: .verseNumber(2))],
            verses: [.init(verse: 1, start: 0, length: second - 1), .init(verse: 2, start: second, length: 14)])
    }

    @Test func aVerseHighlightTakesInItsNumber() {
        let m = sample()
        let resolved = m.resolve([Highlight(.verse(1), style: .bookmark(colour: "#FF0000"))])
        #expect(resolved.count == 1)
        #expect(m.substring(utf16Start: resolved[0].start, length: resolved[0].length) == "1In the beginning<H430> God")
        #expect(resolved[0].style == .bookmark(colour: "#FF0000"))
        let second = m.resolve([Highlight(.verse(2), style: .search)])
        #expect(m.substring(utf16Start: second[0].start, length: second[0].length) == "2And the Earth")
    }

    @Test func aMissingVerseOrAnOutOfRangeRangeIsIgnored() {
        let m = sample()
        #expect(m.resolve([Highlight(.verse(9), style: .search), Highlight(.range(start: 100, length: 5), style: .search),
                           Highlight(.range(start: -1, length: 2), style: .search)]).isEmpty)
        #expect(m.resolve([Highlight(.range(start: 1, length: 2), style: .search)]).first?.length == 2)
    }
}
