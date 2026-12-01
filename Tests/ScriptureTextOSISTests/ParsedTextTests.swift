// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import ScriptureText
import ScriptureTextTestSupport
@testable import ScriptureTextOSIS

/// Parsing once and presenting per option (PocketSword plan D269). That a presentation is what the parser gave for those options
/// before they moved to `present` is checked by the golden files (each fixture's runs) and, over the local corpus, by the digests
/// (`ParsedTextCorpusTests`). Here: every fixture, under each of its runs' module settings and each set of the reader's options,
/// presents to a sound model, and the parsed text holds what every option shows.
@Suite("Parsed once")
struct ParsedTextTests {

    @Test func everyFixturePresentsToASoundModelUnderEveryOption() throws {
        var presented = 0
        for url in try GoldenFiles.fixtureURLs() {
            let fixture = try JSONDecoder().decode(GoldenFixture.self, from: Data(contentsOf: url))
            for run in fixture.runs {
                let parsed = OSISParser(options: run.options, profile: fixture.contentProfile)
                    .parse(fixture.verseEntries, identity: fixture.identity)
                for item in presentationCases() {
                    let model = parsed.present(item.presentation)
                    let label = "\(GoldenFiles.name(of: url)) [\(run.name), \(item.name)]"
                    #expect(model.isConsistent, "\(label)")
                    #expect(model.identity == fixture.identity, "\(label)")
                    let length = model.text.utf16.count
                    for span in model.spans { #expect(span.start >= 0 && span.length > 0 && span.start + span.length <= length, "\(label)") }
                    for word in model.words { #expect(word.start >= 0 && word.length > 0 && word.start + word.length <= length, "\(label)") }
                    if !item.presentation.footnotes || !item.presentation.crossReferences {
                        #expect(model.notes.count <= parsed.full.notes.count, "\(label)")
                    }
                    presented += 1
                }
            }
        }
        #expect(presented > 100)
    }

    /// Presenting again for other options is a pass over the text, not a parse: the full text keeps every gate's content.
    @Test func theFullTextHoldsWhatEveryOptionShows() throws {
        let url = GoldenFiles.directory.appendingPathComponent("parse_once.fixture.json")
        let fixture = try JSONDecoder().decode(GoldenFixture.self, from: Data(contentsOf: url))
        let parsed = OSISParser().parse(fixture.verseEntries, identity: fixture.identity)
        let kinds = Set(parsed.gates.map { $0.kind })
        let wanted: Set<GateKind> = [.heading, .strongsMarker, .morphMarker, .footnoteMarker, .crossReferenceMarker]
        #expect(kinds.isSuperset(of: wanted))
        for gate in parsed.gates {
            #expect(gate.start >= 0 && gate.length > 0 && gate.start + gate.length <= parsed.full.text.utf16.count)
        }
        #expect(!parsed.verseBreaks.isEmpty)
        #expect(parsed.present(Presentation()).text != parsed.full.text, "the markers are cut when Strong's is off")
        var everything = Presentation()
        everything.strongs = true
        everything.morphology = true
        // With everything shown, the full text but for the line ends that show only when headings or notes are hidden.
        let hiddenOnly = parsed.gates.filter { [.withoutHeadings, .withoutFootnotes, .withoutCrossReferences].contains($0.kind) }
        #expect(parsed.present(everything).text.utf16.count == parsed.full.text.utf16.count - hiddenOnly.reduce(0) { $0 + $1.length })
    }
}
