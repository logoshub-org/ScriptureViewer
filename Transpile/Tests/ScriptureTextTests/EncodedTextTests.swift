// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

import XCTest
import Foundation
import ScriptureText

/// Encoded text read into the model (0.4.0), as Swift on macOS and, transpiled, as Kotlin. The fixtures were made by the host's
/// library from public-domain text and our own (eBiblia's `encoded_fixtures` example): the KJV's Psalm 119 three ways, the Fourfold
/// Gospel's Matthew 1 (a GBF commentary, with notes), John 3 from eBible.org's KJV 2006 in USFM with every option on, a small
/// invented chapter with one of everything, and an invented USFM chapter with USFM 3's roles, superscript and ruby (0.5.0).
final class EncodedTextTests: XCTestCase {

    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "ebtx"))
        return try Data(contentsOf: url)
    }

    private func decoded(_ name: String) throws -> ScriptureText {
        try ScriptureText(encoded: try fixture(name))
    }

    private func expected(_ name: String) throws -> String {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "expected_" + name, withExtension: "txt"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    private static let fixtures: [String] = ["chapter_basic", "psalm119_default", "psalm119_markers", "psalm119_lines", "tfg_matt1",
                                             "usfm_kjv_john3", "usfm_roles"]

    private func describe(_ attribute: ScriptureText.Attribute) -> String {
        switch attribute {
        case .block(let role): return "block:" + role.rawValue
        case .verseNumber(let number): return "verseNumber:" + String(number)
        case .redLetter: return "redLetter"
        case .small: return "small"
        case .bold: return "bold"
        case .italic: return "italic"
        case .strongs(let number): return "strongs:" + number.token
        case .morph(let code): return "morph:" + code.token
        case .word(let data): return "word:" + (data.lemmaText ?? "-") + ":" + (data.morphText ?? "-")
        case .footnote(let id): return "footnote:" + id
        case .link(let target): return "link:" + target
        case .divineName: return "divineName"
        case .superscript: return "superscript"
        case .ruby(let gloss): return "ruby:" + gloss
        }
    }

    /// The digest ScriptureText 0.3.3's Psalm 119 tests wrote of the parser's model (`expected_default.txt` and the others are
    /// theirs, unchanged): everything structural, then the text.
    private func parserDigest(_ model: ScriptureText) -> String {
        var out = "utf16=" + String(CodePoints.utf16Length(model.text)) + "\n"
        out += "verses=" + String(model.verses.count) + " spans=" + String(model.spans.count)
        out += " words=" + String(model.words.count) + " notes=" + String(model.notes.count) + "\n"
        for v in model.verses { out += "V " + String(v.verse) + " " + String(v.start) + " " + String(v.length) + "\n" }
        for s in model.spans { out += "S " + describe(s.attribute) + " " + String(s.start) + " " + String(s.length) + "\n" }
        for w in model.words { out += "W " + String(w.verse) + " " + String(w.index) + " " + String(w.start) + " " + String(w.length) + "\n" }
        out += "T " + model.text + "\n"
        return out
    }

    /// Everything about a model, every field of every value, under a label: the same lines from Swift and Kotlin mean the same model.
    private func fullDigest(_ label: String, _ model: ScriptureText) -> String {
        var out = "# " + label + "\n"
        if let identity = model.identity {
            out += "I " + identity.work + " " + identity.versification + " " + identity.book + " "
            out += (identity.chapter.map { String($0) } ?? "-") + "\n"
        }
        out += "utf16=" + String(CodePoints.utf16Length(model.text)) + " verses=" + String(model.verses.count)
        out += " spans=" + String(model.spans.count) + " words=" + String(model.words.count) + " notes=" + String(model.notes.count) + "\n"
        for v in model.verses {
            out += "V " + String(v.verse) + " " + String(v.start) + " " + String(v.length) + " " + v.displayNumber + "\n"
        }
        for s in model.spans {
            out += "S " + describe(s.attribute) + " " + String(s.start) + " " + String(s.length)
            switch s.attribute {
            case .strongs(let number): out += " " + lexical(number)
            case .morph(let code): out += " " + lexical(code)
            case .word(let data):
                for number in data.strongs { out += " " + lexical(number) }
                for code in data.morphology { out += " " + lexical(code) }
                for token in data.unrecognised { out += " ?" + token }
            default: break
            }
            out += "\n"
        }
        for w in model.words { out += "W " + String(w.verse) + " " + String(w.index) + " " + String(w.start) + " " + String(w.length) + "\n" }
        for n in model.notes {
            out += "N " + n.id + " " + n.kind.rawValue + " [" + n.references.joined(separator: "|") + "] " + n.text + "\n"
        }
        out += "T " + model.text + "\n"
        return out
    }

    private func lexical(_ number: StrongsNumber) -> String {
        var language = "-"
        if number.language == StrongsNumber.Language.greek { language = "G" }
        if number.language == StrongsNumber.Language.hebrew { language = "H" }
        return "{" + language + "|" + String(number.number) + "|" + (number.suffix ?? "-") + "}"
    }

    private func lexical(_ code: MorphologyCode) -> String {
        "{" + code.scheme.name + "|" + code.code + "|" + (code.language ?? "-") + "}"
    }

    private func everyDigest() throws -> String {
        var out = ""
        for name in Self.fixtures { out += fullDigest(name, try decoded(name)) }
        return out
    }

    #if !SKIP
    /// macOS only: writes the expected file of every fixture next to the test, when asked (`GENERATE_EXPECTED=1`).
    func testGenerateExpectedWhenAsked() throws {
        guard ProcessInfo.processInfo.environment["GENERATE_EXPECTED"] == "1" else { return }
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Resources")
        try everyDigest().write(to: folder.appendingPathComponent("expected_decoded.txt"), atomically: true, encoding: .utf8)
    }
    #endif

    /// The library's Psalm 119, decoded, is the model ScriptureText 0.3.3's own parser made of it, offset for offset.
    func testPsalm119IsWhatTheParserMade() throws {
        for name in ["default", "markers", "lines"] {
            let model = try decoded("psalm119_" + name)
            XCTAssertEqual(model.verses.count, 176)
            check(name, parserDigest(model), try expected(name))
            XCTAssertEqual(model.identity, PassageIdentity(work: "KJV", versification: "KJV", book: "Ps", chapter: 119))
        }
    }

    /// Every fixture decodes to the same model in Swift and in Kotlin: every field of every span, verse, word and note.
    func testEveryFixtureDecodesTheSame() throws {
        check("decoded", try everyDigest(), try expected("decoded"))
    }

    /// Encoded text version 2 (0.5.0): a role by its name, superscript and ruby, the same in both languages.
    func testUSFMRolesSuperscriptAndRuby() throws {
        let model = try decoded("usfm_roles")
        var roles: [String] = []
        var styles: [String] = []
        for span in model.spans {
            let text = model.substring(utf16Start: span.start, length: span.length) ?? ""
            switch span.attribute {
            case .block(let role): roles.append(role.rawValue)
            case .superscript: styles.append("superscript " + text)
            case .ruby(let gloss): styles.append("ruby " + text + " " + gloss)
            case .bold: styles.append("bold " + text)
            case .italic: styles.append("italic " + text)
            default: break
            }
        }
        XCTAssertEqual(roles, ["ms1", "s1", "s2", "s3", "q1", "q2", "qc", "m", "pi1", "pc", "pr", "li1", "li2", "li3", "ph1"])
        XCTAssertEqual(styles, ["superscript st", "ruby 漢 hàn", "ruby 字 zì", "bold both bold and italic", "italic both bold and italic"])
    }

    // MARK: Another provider (0.4.1)

    private static let noProblems: [String] = []

    /// Every fixture the library made keeps the rules a provider is held to (`validationProblems()`), in both languages.
    func testEveryFixtureKeepsTheRules() throws {
        for name in Self.fixtures {
            XCTAssertEqual(try decoded(name).validationProblems(), Self.noProblems, name)
        }
    }

    /// Every fixture, written as JSON and read back, is the same model, every field, in both languages: JSON is on Android too.
    func testEveryFixtureComesBackFromJSON() throws {
        for name in Self.fixtures {
            let model = try decoded(name)
            let back = try ScriptureText(json: try model.json())
            XCTAssertEqual(fullDigest(name, back), fullDigest(name, model), name)
            XCTAssertEqual(back, model, name)
        }
    }

    /// The model `provider_example.json` holds, built by hand: what a provider that knows nothing of encoded text writes.
    private func providerExample() -> ScriptureText {
        let lexical = LexicalData(strongs: [StrongsNumber(language: StrongsNumber.Language.hebrew, number: 7225)],
                                  morphology: [MorphologyCode(scheme: MorphologyCode.Scheme.oshm, code: "HR/Ncfsa")])
        let spans: [ScriptureText.Span] = [
            ScriptureText.Span(start: 0, length: 17, attribute: ScriptureText.Attribute.block(ParagraphRole.s1)),
            ScriptureText.Span(start: 18, length: 1, attribute: ScriptureText.Attribute.verseNumber(1)),
            ScriptureText.Span(start: 20, length: 2, attribute: ScriptureText.Attribute.word(lexical)),
            ScriptureText.Span(start: 37, length: 4, attribute: ScriptureText.Attribute.divineName),
            ScriptureText.Span(start: 47, length: 1, attribute: ScriptureText.Attribute.footnote(id: "n1")),
            ScriptureText.Span(start: 49, length: 3, attribute: ScriptureText.Attribute.verseNumber(2)),
            ScriptureText.Span(start: 53, length: 18, attribute: ScriptureText.Attribute.redLetter),
            ScriptureText.Span(start: 73, length: 8, attribute: ScriptureText.Attribute.link(target: "John.1.1")),
        ]
        let verses: [ScriptureText.VerseRange] = [
            ScriptureText.VerseRange(verse: 1, start: 18, length: 30),
            ScriptureText.VerseRange(verse: 2, start: 49, length: 33, lastVerse: 3),
        ]
        let words: [ScriptureText.WordAnchor] = [
            ScriptureText.WordAnchor(verse: 1, index: 0, start: 20, length: 2),
            ScriptureText.WordAnchor(verse: 1, index: 1, start: 23, length: 3),
            ScriptureText.WordAnchor(verse: 1, index: 2, start: 27, length: 9),
            ScriptureText.WordAnchor(verse: 1, index: 3, start: 37, length: 4),
            ScriptureText.WordAnchor(verse: 1, index: 4, start: 42, length: 5),
        ]
        return ScriptureText(text: "A Psalm of 𝔇avid\n1 In the beginning LORD spoke* 2-3 Let there be light. John 1:1.",
                             spans: spans, verses: verses, notes: [ScriptureText.Note(id: "n1", text: "Or, said.")], words: words,
                             identity: PassageIdentity(work: "EXAMPLE", versification: "KJV", book: "Ps", chapter: 1))
    }

    /// A provider's JSON, written by hand with only what it needs (a note with no kind or references, a verse with no label, a span
    /// of a kind no reader knows), reads as the model it describes, in both languages, and keeps the rules. The unknown span is left
    /// out; a tap on the word finds its Strong's number.
    func testAProvidersJSONReadsAsTheModelItDescribes() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "provider_example", withExtension: "json"))
        let model = try ScriptureText(json: try Data(contentsOf: url))
        let expected = providerExample()
        XCTAssertEqual(fullDigest("provider", model), fullDigest("provider", expected))
        XCTAssertEqual(model, expected)
        XCTAssertEqual(model.validationProblems(), Self.noProblems)
        XCTAssertEqual(model.tapTarget(atUTF16Offset: 21)?.lexicalData?.strongs.first?.display, "H7225")
        XCTAssertEqual(model.verseRange(containing: 3)?.displayNumber, "2-3")
    }

    /// Only `text` is required.
    func testTheSmallestJSONIsText() throws {
        let data = try XCTUnwrap("{\"text\": \"In the beginning\"}".data(using: String.Encoding.utf8))
        let model = try ScriptureText(json: data)
        XCTAssertEqual(model, ScriptureText(text: "In the beginning"))
        XCTAssertEqual(model.validationProblems(), Self.noProblems)
    }

    /// A text that breaks each rule is told so, the same in both languages.
    func testEachBrokenRuleIsNamed() throws {
        let text = "𝔇a b\nc"   // 𝔇 is two UTF-16 units (0 and 1); a 2, space 3, b 4, line end 5, c 6
        let spans: [ScriptureText.Span] = [
            ScriptureText.Span(start: 1, length: 2, attribute: ScriptureText.Attribute.bold),
            ScriptureText.Span(start: 3, length: 1, attribute: ScriptureText.Attribute.block(ParagraphRole.s1)),
            ScriptureText.Span(start: 6, length: 1, attribute: ScriptureText.Attribute.verseNumber(2)),
            ScriptureText.Span(start: 5, length: 9, attribute: ScriptureText.Attribute.footnote(id: "x")),
        ]
        let verses: [ScriptureText.VerseRange] = [
            ScriptureText.VerseRange(verse: 1, start: 2, length: 3),
            ScriptureText.VerseRange(verse: 2, start: 4, length: 3),
        ]
        let words: [ScriptureText.WordAnchor] = [
            ScriptureText.WordAnchor(verse: 1, index: 1, start: 2, length: 1),
            ScriptureText.WordAnchor(verse: 2, index: 0, start: 2, length: 1),
        ]
        let model = ScriptureText(text: text, spans: spans, verses: verses, notes: [ScriptureText.Note(id: "n", text: "a"),
                                  ScriptureText.Note(id: "n", text: "b")], words: words)
        XCTAssertEqual(model.validationProblems(), [
            "note n: the id is used twice",
            "span 0 (bold): splits a character's two UTF-16 units",
            "span 1 (block): does not cover whole lines",
            "span 2 (footnote): ends at 14, past the text's 7 UTF-16 units",
            "span 2 (footnote): no note has the id x",
            "span 3 (verseNumber 2): not at the start of a range of verse 2",
            "verse 2: starts at 4, inside the verse before it (which ends at 5)",
            "word 1 of verse 1: expected index 0, counting the verse's words from 0",
            "word 0 of verse 2: starts at 2, inside the word before it (which ends at 3)",
            "word 0 of verse 2: at 2, not inside a range of verse 2",
        ])
    }

    /// Whether reading the bytes throws (Skip has no `XCTAssertThrowsError`).
    private func throwsOnReading(_ data: Data) -> Bool {
        do {
            _ = try ScriptureText(encoded: data)
            return false
        } catch {
            return true
        }
    }

    /// Bytes that are not encoded text, of an earlier or a later version, or cut short anywhere throw; nothing is read past the end.
    func testWhatIsNotEncodedTextThrows() throws {
        let good = try fixture("chapter_basic")
        XCTAssertFalse(throwsOnReading(good))
        XCTAssertTrue(throwsOnReading(Data()))
        XCTAssertTrue(throwsOnReading(try XCTUnwrap("not encoded text at all".data(using: String.Encoding.utf8))))
        for version in ["\u{0001}\u{0000}", "\u{0003}\u{0000}"] {
            var other = good.subdata(in: 0..<4)
            other.append(try XCTUnwrap(version.data(using: String.Encoding.utf8)))
            other.append(good.subdata(in: 6..<good.count))
            XCTAssertEqual(other.count, good.count)
            XCTAssertTrue(throwsOnReading(other))
        }
        var cut = 16
        while cut < good.count {
            XCTAssertTrue(throwsOnReading(good.subdata(in: 0..<cut)), "cut at " + String(cut))
            cut += 7
        }
    }

    /// What a viewer asks of the model beyond reading it, which the digests do not show: a verse range holds its own verse and no
    /// other, a bookmark paints one verse, a verse is copied alone, and a search finds its word. (As Kotlin, `contains(verse:)` once
    /// held every verse up to its own, because the parameter hid the property: the Android viewer's tests found it.)
    func testAVerseIsFoundPaintedAndCopiedAlone() throws {
        let model = try decoded("psalm119_default")
        let range = try XCTUnwrap(model.verseRange(containing: 105))
        XCTAssertEqual(range.verse, 105)
        XCTAssertTrue(range.contains(verse: 105))
        XCTAssertFalse(range.contains(verse: 104))
        XCTAssertFalse(range.contains(verse: 106))

        let bookmark = Highlight(Highlight.Target.verse(105), style: HighlightStyle.bookmark(colour: "#3478F6"))
        let painted = model.resolve([bookmark])
        XCTAssertEqual(painted.count, 1)
        if painted.count == 1 {
            let words = try XCTUnwrap(model.substring(utf16Start: painted[0].start, length: painted[0].length))
            XCTAssertTrue(words.hasPrefix("105Thy word is a lamp"), words)   // the number with its text (0.4.1)
        }

        let copied = try XCTUnwrap(model.copiedText(verse: 105))
        XCTAssertTrue(copied.text.hasPrefix("105 Thy word is a lamp"), copied.text)
        XCTAssertFalse(copied.text.contains("106"), copied.text)

        // A range is painted as given; one outside the text is not.
        let marked = model.resolve([Highlight(Highlight.Target.range(start: range.start, length: 3), style: HighlightStyle.search),
                                    Highlight(Highlight.Target.range(start: model.text.count, length: 100), style: HighlightStyle.search)])
        XCTAssertEqual(marked, [ResolvedHighlight(start: range.start, length: 3, style: HighlightStyle.search)])
    }

    /// The spans are in start order, and a tap's search finds what reading every span would (ScriptureTextModel.md): across Psalm 119
    /// with Strong's and morphology markers, at every seventh offset, the target is the one a model holding only the spans that cover
    /// the offset gives, and its verse and word are the ones that hold the offset.
    func testTheSpansAreInOrderAndATapFindsWhatAFullReadWould() throws {
        let model = try decoded("psalm119_markers")
        XCTAssertTrue(ScriptureText.isOrdered(model.spans))
        let spans = model.spans
        let length = CodePoints.utf16Length(model.text)
        var checked = 0
        var offset = 0
        while offset < length {
            var covering: [ScriptureText.Span] = []
            for span in spans where span.start <= offset && offset < span.start + span.length { covering.append(span) }
            let alone = ScriptureText(text: model.text, spans: covering, verses: model.verses, notes: model.notes, words: model.words,
                                      identity: model.identity)
            let found = model.tapTarget(atUTF16Offset: offset)
            XCTAssertEqual(found, alone.tapTarget(atUTF16Offset: offset), "offset \(offset)")
            if let found {
                var verse: Int? = nil
                for range in model.verses where range.start <= offset && offset < range.start + range.length { verse = range.verse; break }
                var word: Int? = nil
                for anchor in model.words where anchor.start <= offset && offset < anchor.start + anchor.length { word = anchor.index; break }
                XCTAssertEqual(found.context.verse, verse, "offset \(offset)")
                XCTAssertEqual(found.context.wordIndex, word, "offset \(offset)")
                checked += 1
            }
            offset += 7
        }
        XCTAssertGreaterThan(checked, 1000)
    }

    /// A character outside the Basic Multilingual Plane is two UTF-16 units: the invented chapter's 𝔊 is read whole, and copying keeps
    /// the pair together (Gothic, a CJK Extension B ideograph, a mathematical letter). Swift once decoded the units one at a time and
    /// made each half a replacement character.
    func testCharactersOutsideTheBasicPlaneStayWhole() throws {
        // the character itself: Skip writes "\u{1D50A}" as Kotlin's "\u1D50A", which is U+1D50 and an A
        XCTAssertTrue(try decoded("chapter_basic").text.contains("Second paragraph 𝔊 with"))
        let words = "𐌰𐌹𐍅 𠀀 𝔄"
        let text = "1" + words
        let length = CodePoints.utf16Length(text)
        let model = ScriptureText(text: text,
                                  spans: [ScriptureText.Span(start: 0, length: 1, attribute: ScriptureText.Attribute.verseNumber(1))],
                                  verses: [ScriptureText.VerseRange(verse: 1, start: 0, length: length)])
        let copied = try XCTUnwrap(model.copiedText(verse: 1))
        XCTAssertEqual(copied.text, "1 " + words)
        let start = CodePoints.utf16Length("1𐌰")
        XCTAssertEqual(model.copiedText(utf16Start: start, length: length - start).text, "𐌹𐍅 𠀀 𝔄")
    }

    /// Decoding takes a few milliseconds for the longest chapter: Psalm 119 with every marker (printed, for the record).
    func testDecodingTime() throws {
        let bytes = try fixture("psalm119_markers")
        for _ in 0..<3 { _ = try ScriptureText(encoded: bytes) }
        var times: [Double] = []
        for _ in 0..<7 {
            let start = Date()
            _ = try ScriptureText(encoded: bytes)
            times.append(Date().timeIntervalSince(start))
        }
        times.sort()
        print("TIMING decode Psalm 119 with markers: " + String(Int(times[3] * 1000000.0)) + " µs")
        XCTAssertLessThan(times[3], 1.0)
    }

    private func check(_ name: String, _ actual: String, _ wanted: String) {
        if actual != wanted {
            let a = actual.split(separator: "\n", omittingEmptySubsequences: false)
            let w = wanted.split(separator: "\n", omittingEmptySubsequences: false)
            var k = 0
            while k < a.count && k < w.count && a[k] == w[k] { k += 1 }
            print("DIFF " + name + " at line " + String(k) + " of " + String(a.count) + "/" + String(w.count))
            print("DIFF actual: " + (k < a.count ? String(a[k]) : "<end>"))
            print("DIFF wanted: " + (k < w.count ? String(w[k]) : "<end>"))
        }
        XCTAssertEqual(actual.count, wanted.count)
        XCTAssertTrue(actual == wanted, name + ": the model differs")
    }
}
