// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

// The rules a text keeps (0.4.1; `ScriptureTextModel.md`, "Providing text"), as a check a provider can run on what it makes. Reading
// encoded text or JSON already refuses what cannot be read safely; this finds a text that reads and breaks a rule: a range outside
// the text or through a character, verses or words that overlap, a verse number away from its verse's start, a block that is not
// whole lines, a word outside its verse or out of count, a footnote with no note.
//
// Written for Skip as well as Swift (Transpile/README.md): integers are `Int`, and the text is read as UTF-16 units.

import Foundation

extension ScriptureText {

    /// What in the text breaks the model's rules, one line each, the first 100 at most; empty when it keeps them all. For a provider
    /// to check what it makes (in its tests, or in a debug build): the viewer does not call it, and draws a text that breaks a rule as
    /// well as it can.
    public func validationProblems() -> [String] {
        var problems: [String] = []
        let limit = 100
        let units = CodePoints.utf16(text)
        let count = units.count

        func add(_ problem: String) {
            if problems.count < limit { problems.append(problem) }
        }
        /// Whether an offset falls between the two units of a character outside the Basic Multilingual Plane.
        func splitsCharacter(_ offset: Int) -> Bool {
            offset > 0 && offset < count && units[offset] >= 0xDC00 && units[offset] <= 0xDFFF
                && units[offset - 1] >= 0xD800 && units[offset - 1] <= 0xDBFF
        }
        /// The problem with a range, or nil when it lies in the text and on character boundaries.
        func rangeProblem(_ start: Int, _ length: Int) -> String? {
            if start < 0 || length < 0 { return "a negative start or length" }
            if start + length > count { return "ends at \(start + length), past the text's \(count) UTF-16 units" }
            if splitsCharacter(start) || splitsCharacter(start + length) { return "splits a character's two UTF-16 units" }
            return nil
        }

        // Spans: in the text, on character boundaries; a block covers whole lines; a verse number starts a range of its verse; a
        // footnote names a note.
        var noteIDs: [String: Int] = [:]
        for note in notes {
            if noteIDs[note.id] != nil { add("note \(note.id): the id is used twice") }
            noteIDs[note.id] = 1
        }
        var index = 0
        for span in spans {
            if let problem = rangeProblem(span.start, span.length) { add("span \(index) (\(ScriptureText.kindName(span.attribute))): \(problem)") }
            switch span.attribute {
            case .footnote(let id):
                if noteIDs[id] == nil { add("span \(index) (footnote): no note has the id \(id)") }
            case .block:
                let end = span.start + span.length
                let startsLine = span.start <= 0 || span.start > count || units[span.start - 1] == 0x0A
                let endsLine = end < 0 || end >= count || units[end] == 0x0A
                if !startsLine || !endsLine { add("span \(index) (block): does not cover whole lines") }
            case .verseNumber(let number):
                if !verses.isEmpty && !startsVerse(number, at: span.start) {
                    add("span \(index) (verseNumber \(number)): not at the start of a range of verse \(number)")
                }
            default:
                break
            }
            index += 1
        }

        // Verses: in the text, in start order, not overlapping; a bridge ends after it starts.
        index = 0
        var previousEnd = 0
        for verse in verses {
            let name = "verse \(verse.displayNumber)"
            if let problem = rangeProblem(verse.start, verse.length) { add("\(name): \(problem)") }
            if let last = verse.lastVerse, last <= verse.verse { add("\(name): the bridge's last verse \(last) is not after its first") }
            if index > 0 && verse.start < previousEnd {
                add("\(name): starts at \(verse.start), inside the verse before it (which ends at \(previousEnd))")
            }
            previousEnd = max(previousEnd, verse.start + verse.length)
            index += 1
        }

        // Words: in the text, in start order, not overlapping, each inside a range of its verse, and counted 0, 1, 2 … in each verse.
        index = 0
        previousEnd = 0
        var nextIndex: [Int: Int] = [:]
        for word in words {
            let name = "word \(word.index) of verse \(word.verse)"
            if let problem = rangeProblem(word.start, word.length) { add("\(name): \(problem)") }
            let expected = nextIndex[word.verse] ?? 0
            if word.index != expected { add("\(name): expected index \(expected), counting the verse's words from 0") }
            nextIndex[word.verse] = word.index + 1
            if index > 0 && word.start < previousEnd {
                add("\(name): starts at \(word.start), inside the word before it (which ends at \(previousEnd))")
            }
            previousEnd = max(previousEnd, word.start + word.length)
            if !verses.isEmpty && !isInsideVerse(word) {
                add("\(name): at \(word.start), not inside a range of verse \(word.verse)")
            }
            index += 1
        }
        return problems
    }

    /// Whether a range of this verse starts at the offset.
    private func startsVerse(_ number: Int, at offset: Int) -> Bool {
        for verse in verses where verse.verse == number && verse.start == offset { return true }
        return false
    }

    /// Whether a word lies inside one of the ranges that hold its verse.
    private func isInsideVerse(_ word: WordAnchor) -> Bool {
        for verse in verses where verse.contains(verse: word.verse) {
            if word.start >= verse.start && word.start + word.length <= verse.start + verse.length { return true }
        }
        return false
    }

    /// The name a span's kind has in JSON (`ScriptureText(json:)`), for messages.
    static func kindName(_ attribute: Attribute) -> String {
        switch attribute {
        case .block: return "block"
        case .verseNumber: return "verseNumber"
        case .redLetter: return "redLetter"
        case .small: return "small"
        case .bold: return "bold"
        case .italic: return "italic"
        case .strongs: return "strongs"
        case .morph: return "morph"
        case .word: return "word"
        case .footnote: return "footnote"
        case .link: return "link"
        case .divineName: return "divineName"
        case .superscript: return "superscript"
        case .ruby: return "ruby"
        }
    }
}
