// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

// Encoded text, version 1 (0.4.0): a `ScriptureText` as bytes, as the host's library makes them. The library parses a module's
// markup and presents it for the reader's options; this reads its bytes into the model, field for field
// (`ScriptureText(encoded:)`). The package and the library do not depend on each other: the host passes the bytes from one to
// the other. The layout (ScriptureTextModel.md, "Encoded text"):
//
// Little-endian; every section starts at a multiple of 8 from the start.
// - Header (16 bytes): "EBTX", the version (u16), flags (u16), the number of sections (u32), 0 (u32); then per section its id, its
//   offset and its length in bytes (three u32). A section this reader does not know is skipped; one it needs and does not find is
//   empty.
// - TEXT (1): the text, UTF-16LE.
// - SPANS (2): the count, then four columns: start, length, value (u32 each), kind (u16). Kinds: 1 block (value: the role's
//   number, `EncodedText.roles`), 2 verse number (the verse), 3 red letter, 4 small, 5 bold, 6 italic, 7 Strong's (a number of
//   LEX), 8 morphology (a code of LEX), 9 word (a datum of LEX), 10 footnote (its id, a string), 11 link (its target, a string),
//   12 divine name. A span of a kind not known is left out: its text shows plain.
// - VERSES (3): the count, then five u32 each: verse, start, length, the last verse of a bridge (0: none), label (a string or
//   NONE).
// - NOTES (4): the count, then five u32 each: id, text (strings), kind (0 footnote, 1 cross reference), its references (first and
//   count in REFS).
// - WORDS (5): the count, then four u32 each: verse, index, start, length.
// - STRINGS (6): the count, count + 1 byte offsets into the blob, the UTF-8 blob.
// - LEX (7): four counts (numbers, codes, data, list); numbers, three u32 each (language: 0 none, 1 Greek, 2 Hebrew; number;
//   suffix, a string or NONE); codes, four u32 each (scheme: 0 other, 1 Robinson, 2 OSHM, 3 Packard, 4 Strong's tense numbers,
//   5 unfoldingWord; the other scheme's name, a string or NONE; the code, a string; the language, a string or NONE); data, six u32
//   each (first and count in the list of its Strong's numbers, its codes, its unrecognised tokens); the list.
// - REFS (8): the count, then string indexes.
// - IDENTITY (9), when there is one: work, versification, book (strings), chapter (NONE: none).
// NONE is 0xFFFFFFFF.
//
// Written for Skip as well as Swift (Instructions.md, the transpiler's rules): integers are `Int`, and the bytes are read through
// `EncodedBytes`, which on Android reads the Kotlin byte array in place.

import Foundation

/// Why bytes are not encoded text this reader can read.
public struct EncodedTextError: Error, Equatable, CustomStringConvertible {
    public var description: String

    public init(_ description: String) {
        self.description = description
    }
}

/// The bytes, read as little-endian integers and strings.
final class EncodedBytes {
    #if SKIP
    let data: Data
    #else
    let bytes: [UInt8]
    #endif
    let count: Int

    init(_ data: Data) {
        #if SKIP
        self.data = data
        #else
        self.bytes = [UInt8](data)
        #endif
        self.count = data.count
    }

    private func check(_ at: Int, _ length: Int) throws {
        if at < 0 || length < 0 || at + length > count { throw EncodedTextError("encoded text: a value past the end") }
    }

    func u8(_ at: Int) throws -> Int {
        try check(at, 1)
        #if SKIP
        // SKIP INSERT: return data.platformValue[at].toInt() and 0xFF
        return 0
        #else
        return Int(bytes[at])
        #endif
    }

    func u16(_ at: Int) throws -> Int {
        try check(at, 2)
        #if SKIP
        // SKIP INSERT: val b = data.platformValue
        // SKIP INSERT: return (b[at].toInt() and 0xFF) or ((b[at + 1].toInt() and 0xFF) shl 8)
        return 0
        #else
        return Int(bytes[at]) | (Int(bytes[at + 1]) << 8)
        #endif
    }

    /// A u32. Kotlin's `Int` has 32 bits, so a value from 2^31 up comes back negative on both platforms: NONE is -1.
    func u32(_ at: Int) throws -> Int {
        try check(at, 4)
        #if SKIP
        // SKIP INSERT: val b = data.platformValue
        // SKIP INSERT: return (b[at].toInt() and 0xFF) or ((b[at + 1].toInt() and 0xFF) shl 8) or ((b[at + 2].toInt() and 0xFF) shl 16) or (b[at + 3].toInt() shl 24)
        return 0
        #else
        let value = Int(bytes[at]) | (Int(bytes[at + 1]) << 8) | (Int(bytes[at + 2]) << 16) | (Int(bytes[at + 3]) << 24)
        return value >= 0x8000_0000 ? value - 0x1_0000_0000 : value
        #endif
    }

    /// `length` bytes of UTF-16LE.
    func utf16(_ at: Int, _ length: Int) throws -> String {
        try check(at, length)
        if length % 2 != 0 { throw EncodedTextError("encoded text: the text is not UTF-16") }
        #if SKIP
        // SKIP INSERT: return String(data.platformValue, at, length, Charsets.UTF_16LE)
        return ""
        #else
        var units: [UInt16] = []
        units.reserveCapacity(length / 2)
        var k = at
        while k < at + length {
            units.append(UInt16(bytes[k]) | (UInt16(bytes[k + 1]) << 8))
            k += 2
        }
        return String(decoding: units, as: UTF16.self)
        #endif
    }

    /// `length` bytes of UTF-8.
    func utf8(_ at: Int, _ length: Int) throws -> String {
        try check(at, length)
        #if SKIP
        // SKIP INSERT: return String(data.platformValue, at, length, Charsets.UTF_8)
        return ""
        #else
        return String(decoding: bytes[at..<(at + length)], as: UTF8.self)
        #endif
    }
}

/// A `ScriptureText`'s parts as encoded text gives them (`ScriptureText(encoded:)`).
struct EncodedText {
    /// The version this reader reads.
    static let version = 1

    /// The paragraph roles by their number in the encoding.
    static let roles: [ParagraphRole] = [
        ParagraphRole.mt, ParagraphRole.cl, ParagraphRole.ms, ParagraphRole.mr, ParagraphRole.s1, ParagraphRole.s2, ParagraphRole.r,
        ParagraphRole.d, ParagraphRole.qa, ParagraphRole.sp, ParagraphRole.q1, ParagraphRole.q2, ParagraphRole.q3, ParagraphRole.q4,
        ParagraphRole.qr, ParagraphRole.li1, ParagraphRole.li2, ParagraphRole.ip, ParagraphRole.io,
    ]

    var text = ""
    var spans: [ScriptureText.Span] = []
    var verses: [ScriptureText.VerseRange] = []
    var notes: [ScriptureText.Note] = []
    var words: [ScriptureText.WordAnchor] = []
    var identity: PassageIdentity? = nil

    private static func corrupt(_ what: String) -> EncodedTextError {
        EncodedTextError("encoded text: " + what)
    }

    /// A string by its index; nil for NONE (-1).
    private static func optionalString(_ strings: [String], _ index: Int) throws -> String? {
        if index == -1 { return nil }
        if index < 0 || index >= strings.count { throw corrupt("a string that is not there") }
        return strings[index]
    }

    private static func string(_ strings: [String], _ index: Int) throws -> String {
        if index < 0 || index >= strings.count { throw corrupt("a string that is not there") }
        return strings[index]
    }

    static func read(_ data: Data) throws -> EncodedText {
        let b = EncodedBytes(data)
        if b.count < 16 { throw EncodedTextError("not encoded text") }
        let magic = [try b.u8(0), try b.u8(1), try b.u8(2), try b.u8(3)]
        if magic != [0x45, 0x42, 0x54, 0x58] { throw EncodedTextError("not encoded text") }   // "EBTX"
        let readVersion = try b.u16(4)
        if readVersion != version { throw EncodedTextError("encoded text version " + String(readVersion) + ", not " + String(version)) }
        let sectionCount = try b.u32(8)
        if sectionCount < 0 || sectionCount > (b.count - 16) / 12 { throw corrupt("too many sections") }

        // the sections: where each starts, -1 for one not there
        var starts: [Int] = [-1, -1, -1, -1, -1, -1, -1, -1, -1, -1]
        var lengths: [Int] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
        var i = 0
        while i < sectionCount {
            let at = 16 + 12 * i
            let id = try b.u32(at)
            let offset = try b.u32(at + 4)
            let length = try b.u32(at + 8)
            if offset < 0 || length < 0 || offset + length > b.count { throw corrupt("a section past the end") }
            if id >= 1 && id < starts.count {
                starts[id] = offset
                lengths[id] = length
            }
            i += 1
        }

        // STRINGS
        var strings: [String] = []
        let stringsAt = starts[6]
        if stringsAt >= 0 {
            let n = try b.u32(stringsAt)
            if n < 0 || n > lengths[6] / 4 { throw corrupt("too many strings") }
            let blob = stringsAt + 4 + 4 * (n + 1)
            strings.reserveCapacity(n)
            var k = 0
            while k < n {
                let from = try b.u32(stringsAt + 4 + 4 * k)
                let to = try b.u32(stringsAt + 8 + 4 * k)
                if from < 0 || to < from || blob + to > stringsAt + lengths[6] { throw corrupt("a string past its section") }
                strings.append(try b.utf8(blob + from, to - from))
                k += 1
            }
        }

        // LEX
        var numbers: [StrongsNumber] = []
        var codes: [MorphologyCode] = []
        var data: [LexicalData] = []
        let lexAt = starts[7]
        if lexAt >= 0 {
            let numberCount = try b.u32(lexAt)
            let codeCount = try b.u32(lexAt + 4)
            let dataCount = try b.u32(lexAt + 8)
            let listCount = try b.u32(lexAt + 12)
            let size = 16 + 4 * (3 * numberCount + 4 * codeCount + 6 * dataCount + listCount)
            if numberCount < 0 || codeCount < 0 || dataCount < 0 || listCount < 0 || size > lengths[7] { throw corrupt("LEX past its section") }
            var at = lexAt + 16
            var k = 0
            while k < numberCount {
                let languageNumber = try b.u32(at)
                var language: StrongsNumber.Language? = nil
                if languageNumber == 1 { language = StrongsNumber.Language.greek }
                if languageNumber == 2 { language = StrongsNumber.Language.hebrew }
                numbers.append(StrongsNumber(language: language, number: try b.u32(at + 4),
                                             suffix: try optionalString(strings, try b.u32(at + 8))))
                at += 12
                k += 1
            }
            k = 0
            while k < codeCount {
                let schemeNumber = try b.u32(at)
                var scheme = MorphologyCode.Scheme.other(try optionalString(strings, try b.u32(at + 4)) ?? "")
                if schemeNumber == 1 { scheme = MorphologyCode.Scheme.robinson }
                if schemeNumber == 2 { scheme = MorphologyCode.Scheme.oshm }
                if schemeNumber == 3 { scheme = MorphologyCode.Scheme.packard }
                if schemeNumber == 4 { scheme = MorphologyCode.Scheme.strongsMorph }
                if schemeNumber == 5 { scheme = MorphologyCode.Scheme.unfoldingWord }
                codes.append(MorphologyCode(scheme: scheme, code: try string(strings, try b.u32(at + 8)),
                                            language: try optionalString(strings, try b.u32(at + 12))))
                at += 16
                k += 1
            }
            let rows = at
            let list = rows + 24 * dataCount
            k = 0
            while k < dataCount {
                let row = rows + 24 * k
                var strongs: [StrongsNumber] = []
                var morphology: [MorphologyCode] = []
                var unrecognised: [String] = []
                let numbersFirst = try b.u32(row)
                let numbersCount = try b.u32(row + 4)
                let codesFirst = try b.u32(row + 8)
                let codesCount = try b.u32(row + 12)
                let tokensFirst = try b.u32(row + 16)
                let tokensCount = try b.u32(row + 20)
                if numbersFirst < 0 || numbersCount < 0 || numbersFirst + numbersCount > listCount
                    || codesFirst < 0 || codesCount < 0 || codesFirst + codesCount > listCount
                    || tokensFirst < 0 || tokensCount < 0 || tokensFirst + tokensCount > listCount {
                    throw corrupt("a word's data past the list")
                }
                var j = 0
                while j < numbersCount {
                    let index = try b.u32(list + 4 * (numbersFirst + j))
                    if index < 0 || index >= numbers.count { throw corrupt("a Strong's number that is not there") }
                    strongs.append(numbers[index])
                    j += 1
                }
                j = 0
                while j < codesCount {
                    let index = try b.u32(list + 4 * (codesFirst + j))
                    if index < 0 || index >= codes.count { throw corrupt("a morphology code that is not there") }
                    morphology.append(codes[index])
                    j += 1
                }
                j = 0
                while j < tokensCount {
                    unrecognised.append(try string(strings, try b.u32(list + 4 * (tokensFirst + j))))
                    j += 1
                }
                data.append(LexicalData(strongs: strongs, morphology: morphology, unrecognised: unrecognised))
                k += 1
            }
        }

        // REFS
        var references: [String] = []
        let refsAt = starts[8]
        if refsAt >= 0 {
            let n = try b.u32(refsAt)
            if n < 0 || 4 + 4 * n > lengths[8] { throw corrupt("REFS past its section") }
            var k = 0
            while k < n {
                references.append(try string(strings, try b.u32(refsAt + 4 + 4 * k)))
                k += 1
            }
        }

        var result = EncodedText()

        // TEXT
        if starts[1] >= 0 { result.text = try b.utf16(starts[1], lengths[1]) }

        // SPANS
        let spansAt = starts[2]
        if spansAt >= 0 {
            let n = try b.u32(spansAt)
            if n < 0 || 4 + 14 * n > lengths[2] { throw corrupt("SPANS past its section") }
            var spans: [ScriptureText.Span] = []
            spans.reserveCapacity(n)
            var k = 0
            while k < n {
                let start = try b.u32(spansAt + 4 + 4 * k)
                let length = try b.u32(spansAt + 4 + 4 * (n + k))
                let value = try b.u32(spansAt + 4 + 4 * (2 * n + k))
                let kind = try b.u16(spansAt + 4 + 12 * n + 2 * k)
                var attribute: ScriptureText.Attribute? = nil
                switch kind {
                case 1:
                    if value < 0 || value >= roles.count { throw corrupt("a paragraph role that is not there") }
                    attribute = ScriptureText.Attribute.block(roles[value])
                case 2: attribute = ScriptureText.Attribute.verseNumber(value)
                case 3: attribute = ScriptureText.Attribute.redLetter
                case 4: attribute = ScriptureText.Attribute.small
                case 5: attribute = ScriptureText.Attribute.bold
                case 6: attribute = ScriptureText.Attribute.italic
                case 7:
                    if value < 0 || value >= numbers.count { throw corrupt("a Strong's number that is not there") }
                    attribute = ScriptureText.Attribute.strongs(numbers[value])
                case 8:
                    if value < 0 || value >= codes.count { throw corrupt("a morphology code that is not there") }
                    attribute = ScriptureText.Attribute.morph(codes[value])
                case 9:
                    if value < 0 || value >= data.count { throw corrupt("a word's data that is not there") }
                    attribute = ScriptureText.Attribute.word(data[value])
                case 10: attribute = ScriptureText.Attribute.footnote(id: try string(strings, value))
                case 11: attribute = ScriptureText.Attribute.link(target: try string(strings, value))
                case 12: attribute = ScriptureText.Attribute.divineName
                default: attribute = nil   // a kind this reader does not know: its text shows plain
                }
                if let attribute {
                    spans.append(ScriptureText.Span(start: start, length: length, attribute: attribute))
                }
                k += 1
            }
            result.spans = spans
        }

        // VERSES
        let versesAt = starts[3]
        if versesAt >= 0 {
            let n = try b.u32(versesAt)
            if n < 0 || 4 + 20 * n > lengths[3] { throw corrupt("VERSES past its section") }
            var verses: [ScriptureText.VerseRange] = []
            verses.reserveCapacity(n)
            var k = 0
            while k < n {
                let at = versesAt + 4 + 20 * k
                var last: Int? = nil
                let lastNumber = try b.u32(at + 12)
                if lastNumber != 0 { last = lastNumber }
                verses.append(ScriptureText.VerseRange(verse: try b.u32(at), start: try b.u32(at + 4), length: try b.u32(at + 8),
                                                       lastVerse: last,
                                                       label: try optionalString(strings, try b.u32(at + 16))))
                k += 1
            }
            result.verses = verses
        }

        // NOTES
        let notesAt = starts[4]
        if notesAt >= 0 {
            let n = try b.u32(notesAt)
            if n < 0 || 4 + 20 * n > lengths[4] { throw corrupt("NOTES past its section") }
            var notes: [ScriptureText.Note] = []
            notes.reserveCapacity(n)
            var k = 0
            while k < n {
                let at = notesAt + 4 + 20 * k
                let first = try b.u32(at + 12)
                let count = try b.u32(at + 16)
                if first < 0 || count < 0 || first + count > references.count { throw corrupt("a note's references past REFS") }
                var cited: [String] = []
                var j = 0
                while j < count {
                    cited.append(references[first + j])
                    j += 1
                }
                let kindNumber = try b.u32(at + 8)
                let kind = kindNumber == 1 ? ScriptureText.Note.Kind.crossReference : ScriptureText.Note.Kind.footnote
                notes.append(ScriptureText.Note(id: try string(strings, try b.u32(at)), text: try string(strings, try b.u32(at + 4)),
                                                references: cited, kind: kind))
                k += 1
            }
            result.notes = notes
        }

        // WORDS
        let wordsAt = starts[5]
        if wordsAt >= 0 {
            let n = try b.u32(wordsAt)
            if n < 0 || 4 + 16 * n > lengths[5] { throw corrupt("WORDS past its section") }
            var words: [ScriptureText.WordAnchor] = []
            words.reserveCapacity(n)
            var k = 0
            while k < n {
                let at = wordsAt + 4 + 16 * k
                words.append(ScriptureText.WordAnchor(verse: try b.u32(at), index: try b.u32(at + 4), start: try b.u32(at + 8),
                                                      length: try b.u32(at + 12)))
                k += 1
            }
            result.words = words
        }

        // IDENTITY
        let identityAt = starts[9]
        if identityAt >= 0 {
            if lengths[9] < 16 { throw corrupt("IDENTITY past its section") }
            let chapter = try b.u32(identityAt + 12)
            var number: Int? = nil
            if chapter != -1 { number = chapter }
            result.identity = PassageIdentity(work: try string(strings, try b.u32(identityAt)),
                                              versification: try string(strings, try b.u32(identityAt + 4)),
                                              book: try string(strings, try b.u32(identityAt + 8)), chapter: number)
        }
        return result
    }
}
