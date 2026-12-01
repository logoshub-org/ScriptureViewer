// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// What the parse-once tests share (PocketSword plan D269): the sets of the reader's options a text parsed once is presented
// for, and the first difference between two models. Each format's test maps a `Presentation` to its own parser's options.

import Foundation
import ScriptureText

public struct PresentationCase {
    public var name: String
    public var presentation: Presentation
}

/// The reader's options in twelve sets: everything on, the defaults, each option off or on alone, everything off.
public func presentationCases() -> [PresentationCase] {
    var cases: [PresentationCase] = []
    func add(_ name: String, _ change: (inout Presentation) -> Void) {
        var presentation = Presentation()
        change(&presentation)
        cases.append(PresentationCase(name: name, presentation: presentation))
    }
    add("everything on") { $0.strongs = true; $0.morphology = true }
    add("defaults") { _ in }
    add("headings off") { $0.headings = false }
    add("footnotes off") { $0.footnotes = false }
    add("cross-references off") { $0.crossReferences = false }
    add("notes off") { $0.footnotes = false; $0.crossReferences = false }
    add("Strong's on") { $0.strongs = true }
    add("morphology on") { $0.morphology = true }
    add("red letter off") { $0.redLetter = false }
    add("verse per line") { $0.versePerLine = true }
    add("accents and points off") { $0.transforms = TextTransforms(greekAccents: false, hebrewPoints: false, hebrewCantillation: false) }
    add("all off") { p in
        p.headings = false; p.footnotes = false; p.crossReferences = false; p.redLetter = false
    }
    return cases
}

/// The first difference between two models, in words, or nil when they are the same.
public func modelDifference(_ got: ScriptureText, _ want: ScriptureText) -> String? {
    if got.text != want.text {
        let a = CodePoints.utf16(got.text), b = CodePoints.utf16(want.text)
        var k = 0
        while k < a.count && k < b.count && a[k] == b[k] { k += 1 }
        func around(_ units: [Int]) -> String {
            let from = max(0, k - 40), to = min(units.count, k + 40)
            let piece = CodePoints.fromUTF16(Array(units[from..<to]))
            return piece.replacingOccurrences(of: "\n", with: "⏎").replacingOccurrences(of: "\u{2060}", with: "⁀")
        }
        return "text at \(k):\n      presented: \(around(a))\n      parsed:    \(around(b))"
    }
    func first<T: Equatable>(_ x: [T], _ y: [T], _ what: String) -> String? {
        guard x != y else { return nil }
        var k = 0
        while k < x.count && k < y.count && x[k] == y[k] { k += 1 }
        let a = k < x.count ? "\(x[k])" : "none"
        let b = k < y.count ? "\(y[k])" : "none"
        return "\(what) \(k) of \(x.count)/\(y.count): presented \(a), parsed \(b)"
    }
    return first(got.spans, want.spans, "span") ?? first(got.verses, want.verses, "verse")
        ?? first(got.words, want.words, "word") ?? first(got.notes, want.notes, "note")
}
