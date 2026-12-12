// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

// What a reader gets when they copy (plan D38, D76): the words, not the machinery. The text on screen carries
// things that mean nothing on a clipboard: footnote and cross-reference letters, Strong's and morphology markers,
// and U+2060 word joiners that keep a note letter on its word. Copying from the model drops those, keeps verse
// numbers as plain numbers set apart by a space ("1 In the beginning … 2 And the earth"), and says which verses
// the text came from and whether it takes in a verse number, so the host can add a reference line: the viewers add one
// only to text with a verse number, so a word or phrase copied alone is copied as it is.

extension ScriptureText {

    public struct CopiedText: Equatable, Sendable {
        public var text: String
        /// The first and last verse the copied text touches, or nil for text with no verses (a dictionary entry).
        public var verses: ClosedRange<Int>?
        /// Whether the copied range takes in a verse number, or part of one: the viewers put the reference line above such
        /// text only.
        public var takesInVerseNumber: Bool

        public init(text: String, verses: ClosedRange<Int>?, takesInVerseNumber: Bool = false) {
            self.text = text
            self.verses = verses
            self.takesInVerseNumber = takesInVerseNumber
        }
    }

    /// The text of a UTF-16 range, as copied.
    public func copiedText(utf16Start start: Int, length: Int) -> CopiedText {
        let units = CodePoints.utf16(text)
        let lower = max(0, min(start, units.count)), upper = max(lower, min(start + length, units.count))
        guard lower < upper else { return CopiedText(text: "", verses: nil) }

        // The markers inside the range: footnote, Strong's and morphology markers are left out, and a verse number is set apart
        // by spaces. Only spans that reach into the range matter. The spans are in start order, and all these kinds are tappable,
        // so the search finds the last span starting before the range's end and walks back only while `tapReach` says an earlier
        // one could still reach into the range (ScriptureTextModel.md).
        let spans = self.spans
        var dropped = [Bool](repeating: false, count: upper - lower)
        var numberStarts = Set<Int>(), numberEnds = Set<Int>()
        var index = ScriptureText.lastIndex(startingAtOrBefore: upper - 1, count: spans.count) { spans[$0].start }
        while index >= 0 && tapReach(at: index) > lower {
            let span = spans[index]
            index -= 1
            let end = min(span.start + span.length, units.count)
            guard span.start < end, end > lower else { continue }
            switch span.attribute {
            case .footnote, .strongs, .morph:
                for i in max(span.start, lower)..<min(end, upper) { dropped[i - lower] = true }
            case .verseNumber:
                numberStarts.insert(span.start)
                numberEnds.insert(end)
            default:
                break
            }
        }

        var out: [Int] = []
        func endsInSpace() -> Bool { out.last.map { $0 == 0x20 || $0 == 0x0A } ?? true }
        for i in lower..<upper {
            if numberEnds.contains(i), !dropped[i - lower], units[i] != 0x20, units[i] != 0x0A, !endsInSpace() { out.append(0x20) }
            if dropped[i - lower] || units[i] == 0x2060 { continue }
            if numberStarts.contains(i), !endsInSpace() { out.append(0x20) }
            out.append(units[i])
        }

        // One space between words, none at the ends of a line or of the text.
        let joined = CodePoints.fromUTF16(out)
        let lines = joined.split(separator: "\n", omittingEmptySubsequences: false).map { line in
            line.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        }
        var firstLine = 0
        var lastLine = lines.count
        while firstLine < lastLine, lines[firstLine].isEmpty { firstLine += 1 }
        while lastLine > firstLine, lines[lastLine - 1].isEmpty { lastLine -= 1 }
        var cleaned = ""
        var li = firstLine
        while li < lastLine {
            if li > firstLine { cleaned += "\n" }
            cleaned += lines[li]
            li += 1
        }

        let touched = verses.filter { $0.length > 0 && $0.start < upper && $0.start + $0.length > lower }
        let range = touched.map(\.verse).min().flatMap { first in touched.map(\.endVerse).max().map { first...$0 } }
        return CopiedText(text: cleaned, verses: range, takesInVerseNumber: !numberStarts.isEmpty)
    }

    /// One whole verse, as copied, or nil when the text has no such verse. A verse of a bridge copies the bridge; a
    /// verse in parts (14a, 14b) copies from its first part to its last.
    public func copiedText(verse: Int) -> CopiedText? {
        let parts = verses.filter { $0.contains(verse: verse) }
        guard let first = parts.first, let last = parts.last else { return nil }
        return copiedText(utf16Start: first.start, length: last.start + last.length - first.start)
    }

    /// One whole verse as the reader copies and shares it: its words, with the host's reference line above them when the host gives one.
    public func copiedText(verse: Int, referenceLine: (ClosedRange<Int>) -> String?) -> String? {
        guard let copied = copiedText(verse: verse) else { return nil }
        guard let range = copied.verses, let line = referenceLine(range), !line.isEmpty else { return copied.text }
        return line + "\n" + copied.text
    }
}
