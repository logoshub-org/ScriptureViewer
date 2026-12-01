// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest
import Foundation
import ScriptureText
import ScriptureTextOSIS
import ScriptureTextGBF
import ScriptureTextThML
import ScriptureTextTEI
import ScriptureTextPlain
import ScriptureTextSource

/// The parsers other than OSIS, and the module source's choice among them, run as Swift and as Kotlin over the same input: four GBF
/// chapters from the committed test modules (YLT Genesis 1, Weymouth Matthew 5, and the commentaries DTN Genesis 1 and TFG Matthew 1,
/// with reference marks and notes), each read as every source type, and sample entries for ThML, TEI and plain text. The expected
/// file was written by the Swift run; the Kotlin run must give the same.
final class ParserParityTests: XCTestCase {

    func testEveryParserMatchesSwift() throws {
        let actual = try digests()
        let url = try XCTUnwrap(Bundle.module.url(forResource: "expected_parsers", withExtension: "txt"))
        let wanted = try String(contentsOf: url, encoding: .utf8)
        if actual != wanted {
            let a = actual.split(separator: "\n", omittingEmptySubsequences: false)
            let w = wanted.split(separator: "\n", omittingEmptySubsequences: false)
            var k = 0
            while k < a.count && k < w.count && a[k] == w[k] { k += 1 }
            var label = ""
            var j = 0
            while j <= k && j < a.count {
                if a[j].hasPrefix("# ") { label = String(a[j]) }
                j += 1
            }
            print("DIFF parsers at line " + String(k) + " in " + label)
            print("DIFF actual: " + (k < a.count ? String(a[k]) : "<end>"))
            print("DIFF wanted: " + (k < w.count ? String(w[k]) : "<end>"))
        }
        XCTAssertTrue(actual == wanted, "the parsers' output differs from Swift's")
    }

    #if !SKIP
    /// macOS only: writes the expected file next to the test, when asked (GENERATE_EXPECTED=1).
    func testGenerateParserExpectedWhenAsked() throws {
        guard ProcessInfo.processInfo.environment["GENERATE_EXPECTED"] == "1" else { return }
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Resources")
        try digests().write(to: folder.appendingPathComponent("expected_parsers.txt"), atomically: true, encoding: .utf8)
    }
    #endif

    /// The warm-up runs as Kotlin (it is for Android).
    /// A dictionary entry's link after Hebrew with points and a transliteration with accents (as Strong's Hebrew entries are): the link
    /// covers its own text on both platforms (the Android study panel showed it over other letters, D271).
    func testAThMLLinkAfterHebrewAndAccentsCoversItsOwnText() throws {
        let raw = "<a name=\"07965\"><b>7965</b></a><br /> שָׁלוֹם<br /> [shâlôm] \\<i>shaw-lome'</i>\\<br /> From <a href=\"sword://StrongsRealHebrew/07999\">7999</a>; <i>safe</i>, i.e. {well}."
        let text = ThMLParser(options: ThMLParser.Options(module: "StrongsRealHebrew"), profile: ScriptureContentProfile.dictionary)
            .parse(raw).present(Presentation())
        var linked: [String] = []
        for span in text.spans {
            switch span.attribute {
            case .link:
                linked.append(text.substring(utf16Start: span.start, length: span.length) ?? "?")
            default:
                break
            }
        }
        XCTAssertEqual(linked, ["7999"], text.text)
    }

    /// Text joined or shifted after Hebrew keeps its spans on their own text on both platforms: Kotlin's `utf16.count` counts UTF-8
    /// bytes, so code that measured with it put every span after Hebrew too far along on Android (the study panel's links, D271).
    func testSpansAfterHebrewStayOnTheirTextWhenJoinedOrShifted() throws {
        let hebrew = "שָׁלוֹם peace "
        let link = ScriptureText.Attribute.link(target: "sword://StrongsRealHebrew/07999")
        let first = ScriptureText(text: hebrew + "7999", spans: [ScriptureText.Span(start: CodePoints.utf16Length(hebrew), length: 4, attribute: link)])
        let second = ScriptureText(text: hebrew + "H8003", spans: [ScriptureText.Span(start: CodePoints.utf16Length(hebrew), length: 5, attribute: link)])
        let joined = DetailContent(title: "H7965", sections: [DetailContent.Section(title: "אָב", text: first),
                                                              DetailContent.Section(title: "N-NSF", text: second)]).combined
        var linked: [String] = []
        for span in joined.spans {
            switch span.attribute {
            case .link:
                linked.append(joined.substring(utf16Start: span.start, length: span.length) ?? "?")
            default:
                break
            }
        }
        XCTAssertEqual(linked, ["7999", "H8003"], joined.text)

        let headed = first.prependingHeading("אָב father")
        var underHeading: [String] = []
        for span in headed.spans {
            switch span.attribute {
            case .link:
                underHeading.append(headed.substring(utf16Start: span.start, length: span.length) ?? "?")
            default:
                break
            }
        }
        XCTAssertEqual(underHeading, ["7999"], headed.text)
    }

    func testWarmUpRuns() throws {
        ScriptureModuleSource.warmUp(rounds: 2)
    }

    /// GBF parse time grows in proportion to the text (see `ParseTiming`): a commentary chapter eight times over.
    func testGBFParseTimeGrowsInProportionToTheText() throws {
        let texts = try strings("tfg_matt1")
        var one: [ChapterEntries.Entry] = []
        var many: [ChapterEntries.Entry] = []
        var verse = 0
        for round in 0..<ParseTiming.factor {
            for text in texts {
                if round == 0 { one.append(ChapterEntries.Entry(verse: verse, text: text)) }
                many.append(ChapterEntries.Entry(verse: verse, text: text))
                verse += 1
            }
        }
        let parser = GBFParser(profile: ScriptureContentProfile.commentary)
        let shown = Presentation()
        let single = try ParseTiming.median { _ = parser.parse(one).present(shown) }
        let longer = try ParseTiming.median { _ = parser.parse(many).present(shown) }
        print("TIMING GBF TFG Matthew 1: " + ParseTiming.describe(single) + " once, " + ParseTiming.describe(longer) + " eight times")
        XCTAssertLessThan(longer / single, ParseTiming.limit, "eight times the text took " + String(longer / single) + " times as long")
    }

    // MARK: Input

    private func strings(_ name: String) throws -> [String] {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json"))
        return try JSONDecoder().decode([String].self, from: try Data(contentsOf: url))
    }

    private func digests() throws -> String {
        var out = ""
        let chapters: [Pick] = [Pick(file: "ylt_gen1", book: "Gen", chapter: 1, commentary: false),
                                Pick(file: "weymouth_matt5", book: "Matt", chapter: 5, commentary: false),
                                Pick(file: "dtn_gen1", book: "Gen", chapter: 1, commentary: true),
                                Pick(file: "tfg_matt1", book: "Matt", chapter: 1, commentary: true)]
        var full = ScriptureDisplayOptions()
        full.strongs = true
        full.morph = true
        full.footnotes = true
        full.crossReferences = true
        full.headings = true
        full.redLetter = true
        let displays: [ScriptureDisplayOptions] = [ScriptureDisplayOptions(), full]
        let types: [ScriptureSourceType] = [ScriptureSourceType.gbf, ScriptureSourceType.thml, ScriptureSourceType.plain,
                                            ScriptureSourceType.tei, ScriptureSourceType.osis]
        for pick in chapters {
            let texts = try strings(pick.file)
            var entries: [ChapterEntries.Entry] = []
            var index = 0
            for text in texts {
                entries.append(ChapterEntries.Entry(verse: index, text: text))
                index += 1
            }
            for type in types {
                let reader = SampleReader(facts: ScriptureModuleFacts(name: "Sample", sourceType: type),
                                          chapter: RawChapter(book: pick.book, chapter: pick.chapter, entries: entries))
                let source = ScriptureModuleSource(reader: reader)
                var d = 0
                for display in displays {
                    let label = pick.file + " " + type.rawValue + " display" + String(d)
                    if let model = source.chapter(module: "Sample", reference: pick.book + " " + String(pick.chapter), display: display,
                                                  commentary: pick.commentary) {
                        out += ModelDigest.of(label, model)
                    } else {
                        out += "# " + label + " nil\n"
                    }
                    if let verse = source.verse(module: "Sample", chapterReference: "", verse: 1, display: display) {
                        out += ModelDigest.of(label + " verse 1", verse)
                    }
                    d += 1
                }
            }
            // The GBF parser with its other line rule.
            out += ModelDigest.of(pick.file + " gbf preserve",
                                  GBFParser(lineBreaks: GBFParser.LineBreaks.preserve).parse(ChapterEntries.shown(entries)).present(Presentation()))
        }
        var k = 0
        for sample in try strings("tei_samples") {
            out += ModelDigest.of("tei " + String(k), TEIParser(options: TEIParser.Options(module: "StrongsGreek")).parse(sample).present(Presentation()))
            k += 1
        }
        k = 0
        for sample in try strings("thml_samples") {
            let options = ThMLParser.Options(module: "TSK")
            var markers = Presentation()
            markers.strongs = true
            markers.morphology = true
            out += ModelDigest.of("thml " + String(k), ThMLParser(options: options).parse(sample).present(markers))
            out += ModelDigest.of("thml commentary " + String(k),
                          ThMLParser(options: options, profile: ScriptureContentProfile.commentary)
                              .parse([ChapterEntries.Entry(verse: 1, text: sample), ChapterEntries.Entry(verse: 2, text: sample)])
                              .present(markers))
            k += 1
        }
        k = 0
        for sample in try strings("plain_samples") {
            out += ModelDigest.of("plain " + String(k), PlainTextParser().parse(sample).full)
            var preserve = PlainTextParser.Options()
            preserve.lineBreaks = PlainTextParser.Options.LineBreaks.preserve
            out += ModelDigest.of("plain preserve " + String(k), PlainTextParser(options: preserve).parse(sample).full)
            k += 1
        }
        return out
    }
}

/// A chapter to read, by its file of raw entries.
struct Pick {
    var file: String
    var book: String
    var chapter: Int
    var commentary: Bool
}

/// One module with one chapter: what the module source reads through.
struct SampleReader: RawChapterReading {
    var facts: ScriptureModuleFacts
    var chapter: RawChapter

    func facts(forModule name: String) -> ScriptureModuleFacts? { facts }
    func rawChapter(forModule name: String, reference: String) -> RawChapter? { chapter }
    func plainChapter(forModule name: String, reference: String) -> RawChapter? { chapter }
}
