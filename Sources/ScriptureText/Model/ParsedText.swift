// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// A text parsed once, whatever the reader's display options (PocketSword plan D264 step 2, D269; `ScriptureTextModel.md`,
// "Parsed once, presented per option"). The parse writes everything an option could show: headings, footnote and
// cross-reference markers, Strong's and morphology markers, red letter, accents and points; each part an option can hide is
// marked by a gate. `present` makes the `ScriptureText` a viewer draws for one set of options, in one pass over the text: the
// gated parts that are off are cut out, the spaces and line ends either side of a cut are settled, red letter is dropped when
// off, a verse starts on its own line when asked, accents and points are taken out when asked, and every offset is mapped.
// Turning an option on or off presents again; it never parses again.

import Foundation

/// What a gate holds: text that one of the reader's options shows.
public enum GateKind: Hashable, Sendable {
    /// A heading the Headings option shows (a canonical one, such as a Psalm title, is not gated).
    case heading
    /// A Strong's number marker (`<H7225>`).
    case strongsMarker
    /// A morphology marker (`(N-NSF)`).
    case morphMarker
    /// A footnote's marker ("n", with the word joiners that tie it to its word).
    case footnoteMarker
    /// A cross-reference note's marker ("x").
    case crossReferenceMarker
    /// The other way round: a line end shown only when headings are hidden (a shown heading takes the blank line beside it).
    case withoutHeadings
    /// A line end shown only when footnotes are hidden: the breaks either side of a paragraph that holds only a footnote meet
    /// in a blank line once it is gone.
    case withoutFootnotes
    /// The same for a cross-reference.
    case withoutCrossReferences
}

/// A stretch of `ParsedText.full.text` that one option shows, in UTF-16 code units.
public struct Gate: Equatable, Sendable {
    public var start: Int
    public var length: Int
    public var kind: GateKind

    public init(start: Int, length: Int, kind: GateKind) {
        self.start = start
        self.length = length
        self.kind = kind
    }
}

/// The reader's options that `present` applies.
public struct Presentation: Equatable, Sendable {
    public var headings = true
    public var footnotes = true
    public var crossReferences = true
    public var strongs = false
    public var morphology = false
    public var redLetter = true
    public var versePerLine = false
    /// What to keep of accents and points (D47); the identity keeps everything.
    public var transforms = TextTransforms()

    public init() {}

    /// The reader's preferences, with what to keep of accents and points (a module's conf decides which of its marks the
    /// preferences reach: `ScriptureModuleFacts.textTransforms`).
    public init(display: ScriptureDisplayOptions, transforms: TextTransforms) {
        headings = display.headings
        footnotes = display.footnotes
        crossReferences = display.crossReferences
        strongs = display.strongs
        morphology = display.morph
        redLetter = display.redLetter
        versePerLine = display.versePerLine
        self.transforms = transforms
    }

    /// Whether a gate of `kind` is shown.
    public func shows(_ kind: GateKind) -> Bool {
        switch kind {
        case .heading: return headings
        case .strongsMarker: return strongs
        case .morphMarker: return morphology
        case .footnoteMarker: return footnotes
        case .crossReferenceMarker: return crossReferences
        case .withoutHeadings: return !headings
        case .withoutFootnotes: return !footnotes
        case .withoutCrossReferences: return !crossReferences
        }
    }
}

/// A text parsed once: everything an option could show, and what each option governs.
public struct ParsedText: Equatable, Sendable {
    /// The text with every gate shown, red letter on, accents and points kept, verses run on.
    public var full: ScriptureText
    /// The parts an option shows, in start order.
    public var gates: [Gate]
    /// Where a verse starts after a space (the offset of that space): "verse per line" puts a line end there.
    public var verseBreaks: [Int]

    public init(full: ScriptureText, gates: [Gate] = [], verseBreaks: [Int] = []) {
        self.full = full
        self.gates = gates
        self.verseBreaks = verseBreaks
    }

    /// The same text with each verse on its own line whatever the reader chooses (a commentary that always shows it so): the
    /// verse breaks become line ends in the full text.
    public func withVersesOnTheirOwnLines() -> ParsedText {
        guard !verseBreaks.isEmpty else { return self }
        var units = CodePoints.utf16(full.text)
        for offset in verseBreaks where offset >= 0 && offset < units.count && units[offset] == 0x20 { units[offset] = 0x0A }
        var result = self
        result.full.text = CodePoints.fromUTF16(units)
        result.verseBreaks = []
        return result
    }

    /// The text a viewer draws for `options`.
    public func present(_ options: Presentation) -> ScriptureText {
        let units = CodePoints.utf16(full.text)
        let count = units.count

        // What is cut: every unit of a gate whose option is off.
        var removed = [Bool](repeating: false, count: count)
        var anyRemoved = false
        for gate in gates where !options.shows(gate.kind) {
            var k = max(0, gate.start)
            let end = min(count, gate.start + gate.length)
            while k < end { removed[k] = true; k += 1 }
            if end > gate.start { anyRemoved = true }
        }
        var lineBreakAt = [Bool](repeating: false, count: options.versePerLine ? count : 0)
        if options.versePerLine {
            for offset in verseBreaks where offset >= 0 && offset < count && units[offset] == 0x20 { lineBreakAt[offset] = true }
        }
        let transforms = options.transforms
        var markersShown = false
        for gate in gates where options.shows(gate.kind) && (gate.kind == GateKind.strongsMarker || gate.kind == GateKind.morphMarker) {
            markersShown = true
            break
        }
        if !anyRemoved && !options.versePerLine && transforms.isIdentity && !markersShown {
            return options.redLetter ? full : withoutRedLetter(full)
        }

        // One pass: the kept units, with the spaces either side of a cut settled. `map[k]` is where unit k lands (a cut unit
        // lands where the text after it starts), `map[count]` the new length.
        // Where a verse number ends: a space a cut leaves straight after one goes (a verse's number is written at its first
        // content, never before a space).
        var afterVerseNumber = [Bool](repeating: false, count: anyRemoved ? count + 1 : 0)
        if anyRemoved {
            for span in full.spans {
                if case .verseNumber = span.attribute, span.start + span.length <= count { afterVerseNumber[span.start + span.length] = true }
            }
        }
        var cutFrom = -1                // where the cut since the last unit written began
        var out: [Int] = []
        out.reserveCapacity(count)
        var map = [Int](repeating: 0, count: count + 1)
        var cut = false                 // a cut since the last unit written
        var afterGreek = false
        var k = 0
        while k < count {
            map[k] = out.count
            if removed[k] {
                if !cut { cutFrom = k }
                cut = true
                k += 1
                continue
            }
            var unit = units[k]
            if options.versePerLine && lineBreakAt[k] { unit = 0x0A }
            if cut {
                cut = false
                // A line end a cut leaves at the very start goes. (A unit dropped here writes nothing, so the text is still
                // just after the cut.)
                if unit == 0x0A && out.isEmpty {
                    cut = true
                    k += 1
                    continue
                }
                // Line ends either side of a cut that took a whole line: the larger of the two runs stays, as the breaks
                // either side would have met in one place (a blank line or not) had the cut part never been written.
                if unit == 0x0A && out[out.count - 1] == 0x0A {
                    var before = 0
                    while before < out.count && out[out.count - 1 - before] == 0x0A { before += 1 }
                    var after = 0
                    while k + after < count && !removed[k + after] && units[k + after] == 0x0A { after += 1 }
                    var add = after - before
                    var step = 0
                    while step < after {
                        map[k + step] = out.count
                        if add > 0 { out.append(0x0A); add -= 1 }
                        step += 1
                    }
                    k += after
                    continue
                }
                let last = out.isEmpty ? 0x0A : out[out.count - 1]
                // A word joiner after a cut joins nothing when a space or a line end stands before it (D37 joins a note's
                // marker to the word before it, and the word was what the cut took).
                if unit == 0x2060 && (last == 0x20 || last == 0x0A) {
                    cut = true
                    k += 1
                    continue
                }
                // A space after a cut, where a line end already stands (or nothing does), or a verse number ends, goes.
                if unit == 0x20 && (last == 0x0A || (cutFrom >= 0 && cutFrom < afterVerseNumber.count && afterVerseNumber[cutFrom])) {
                    cut = true
                    k += 1
                    continue
                }
                // A space or line end after a cut takes the place of a space before it: the text before the cut ends
                // where it did before the space (a verse, a line), and the space after the cut is the one kept.
                if (unit == 0x20 || unit == 0x0A) && last == 0x20 {
                    out.removeLast()
                    var back = k
                    while back > 0 && map[back - 1] > out.count { map[back - 1] = out.count; back -= 1 }
                    map[k] = out.count
                }
            }
            if !transforms.isIdentity {
                // Accents and points are in the Basic Multilingual Plane; a surrogate is never one.
                if unit >= 0xD800 && unit <= 0xDFFF {
                    afterGreek = false
                } else {
                    let changed = transforms.transformed(unit, afterGreek: afterGreek)
                    afterGreek = transforms.greekState(after: unit, afterGreek: afterGreek)
                    if changed < 0 {
                        // Taken out as if never written: spaces either side of a word that was only marks meet as at a cut.
                        if !cut { cutFrom = k }
                        cut = true
                        k += 1
                        continue
                    }
                    unit = changed
                }
            }
            out.append(unit)
            k += 1
        }
        // A space a cut left at the very end goes.
        if cut, let last = out.last, last == 0x20 { out.removeLast() }
        map[count] = out.count
        var fix = count - 1
        while fix >= 0 && map[fix] > out.count { map[fix] = out.count; fix -= 1 }

        let text = CodePoints.fromUTF16(out)
        return mapped(text: text, map: map, removed: removed, units: units, options: options)
    }

    // MARK: Mapping

    private func mapped(text: String, map: [Int], removed: [Bool], units: [Int], options: Presentation) -> ScriptureText {
        let count = removed.count
        func at(_ offset: Int) -> Int { map[max(0, min(offset, count))] }
        func wholyCut(_ start: Int, _ length: Int) -> Bool {
            guard length > 0 else { return false }
            var k = max(0, start)
            let end = min(count, start + length)
            while k < end {
                if !removed[k] { return false }
                k += 1
            }
            return end > max(0, start)
        }

        var spans: [ScriptureText.Span] = []
        var droppedNotes = Set<String>()
        for span in full.spans {
            if !options.redLetter && span.attribute == ScriptureText.Attribute.redLetter { continue }
            if wholyCut(span.start, span.length) {
                if case .footnote(let id) = span.attribute { droppedNotes.insert(id) }
                continue
            }
            // A span that started inside a cut (a block opened before a heading) starts at the first content after it, as
            // a span starts at its first content when the cut part was never written.
            var from = span.start
            if from >= 0 && from < count && removed[from] {
                while from < count && from < span.start + span.length
                        && (removed[from] || units[from] == 0x0A || units[from] == 0x20) { from += 1 }
            }
            let start = at(from)
            let end = at(span.start + span.length)
            guard end > start else { continue }
            spans.append(ScriptureText.Span(start: start, length: end - start, attribute: span.attribute))
        }
        let presented = CodePoints.utf16(text)
        var verses: [ScriptureText.VerseRange] = []
        for verse in full.verses {
            var range = verse
            var start = at(verse.start)
            // A verse whose text is all cut is empty where its parse would leave it: at the end of the text before it,
            // before the line end or space the next text brings.
            if wholyCut(verse.start, verse.length) {
                while start > 0 && (presented[start - 1] == 0x0A || presented[start - 1] == 0x20) { start -= 1 }
                range.start = start
                range.length = 0
            } else {
                // A verse whose first content was cut (with no number before it) starts at its first content after the cut,
                // as a span does.
                var from = verse.start
                if from >= 0 && from < count && removed[from] {
                    while from < count && from < verse.start + verse.length
                            && (removed[from] || units[from] == 0x0A || units[from] == 0x20) { from += 1 }
                    start = at(from)
                }
                range.start = start
                range.length = max(0, at(verse.start + verse.length) - start)
            }
            verses.append(range)
        }
        // A marker shown inside a word ends the word's range there (`God<2316>'s` is "God"; its index is the word's either way).
        var markerStarts: [Int] = []
        for gate in gates where options.shows(gate.kind) && (gate.kind == GateKind.strongsMarker || gate.kind == GateKind.morphMarker) {
            markerStarts.append(gate.start)
        }
        var words: [ScriptureText.WordAnchor] = []
        for word in full.words {
            if wholyCut(word.start, word.length) { continue }
            var finish = word.start + word.length
            // The first marker after the word's start (anchors need not be in text order).
            var low = 0
            var high = markerStarts.count
            while low < high {
                let middle = (low + high) / 2
                if markerStarts[middle] <= word.start { low = middle + 1 } else { high = middle }
            }
            if low < markerStarts.count && markerStarts[low] < finish { finish = markerStarts[low] }
            let start = at(word.start)
            let end = at(finish)
            guard end > start else { continue }
            words.append(ScriptureText.WordAnchor(verse: word.verse, index: word.index, start: start, length: end - start))
        }
        var notes: [ScriptureText.Note] = []
        for note in full.notes where !droppedNotes.contains(note.id) {
            var kept = note
            if !options.transforms.isIdentity { kept.text = options.transforms.apply(note.text) }
            notes.append(kept)
        }
        var result = ScriptureText(text: text, spans: spans, verses: verses, notes: notes, words: words)
        result.identity = full.identity
        return result
    }

    private func withoutRedLetter(_ model: ScriptureText) -> ScriptureText {
        var result = model
        result.spans = model.spans.filter { $0.attribute != ScriptureText.Attribute.redLetter }
        return result
    }
}
