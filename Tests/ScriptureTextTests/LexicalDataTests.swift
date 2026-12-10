// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

import Foundation
import Testing
@testable import ScriptureText

/// Strong's numbers and morphology codes as values (ScriptureTextModel.md, "Typed Strong's numbers and morphology"): each source's
/// text parses to the same value, and the value gives back a token.
@Suite("Lexical data")
struct LexicalDataTests {

    private func strongs(_ token: String) -> StrongsNumber? { StrongsNumber.parse(token) }
    private func morph(_ token: String) -> MorphologyCode? { MorphologyCode.parse(token) }

    @Test func everySourcesFormOfAStrongsNumberIsTheSameNumber() {
        let h7225 = StrongsNumber(language: .hebrew, number: 7225)
        for token in ["strong:H07225", "strong:H7225", "H07225", "h7225", "Strongs:H7225", "strong:H 7225", "H 07225"] {
            #expect(strongs(token) == h7225, "\(token)")
        }
        #expect(strongs("strong:G3056") == StrongsNumber(language: .greek, number: 3056))
        #expect(strongs("3056") == StrongsNumber(language: nil, number: 3056), "bare digits name no language")
        #expect(strongs("strong:H1234a") == StrongsNumber(language: .hebrew, number: 1234, suffix: "a"))
        #expect(strongs("H0") == StrongsNumber(language: .hebrew, number: 0))
    }

    @Test func whatIsNotAStrongsNumberIsNil() {
        for token in ["lemma.TR:και", "lemma.usfm:bara", "strong:", "strong:H", "x-foo:H7225", "H72-25", "G3056!", "", "H1234567890"] {
            #expect(strongs(token) == nil, "\(token)")
        }
    }

    @Test func aStrongsNumberShowsAndGivesBackItsToken() {
        #expect(strongs("strong:H07225")?.display == "H7225")
        #expect(strongs("strong:H07225")?.token == "strong:H7225")
        #expect(strongs("3056")?.display == "3056")
        #expect(strongs("H1234a")?.display == "H1234a")
        #expect(strongs("strong:H7225b").flatMap { strongs($0.token) } == strongs("strong:H7225b"))
    }

    @Test func aSearchMatchesTheNumberInEitherLanguageWhenOneIsBare() throws {
        let h430 = try #require(strongs("H0430"))
        #expect(h430.matches(try #require(strongs("H430"))))
        #expect(h430.matches(try #require(strongs("430"))))
        #expect(try #require(strongs("430")).matches(h430))
        #expect(!h430.matches(try #require(strongs("G430"))))
        #expect(h430.matches(try #require(strongs("H430a"))), "a sense of the number is the number")
        #expect(!h430.matches(try #require(strongs("H431"))))
    }

    @Test func eachSourcesMorphologyHasItsScheme() {
        #expect(morph("robinson:N-NSF") == MorphologyCode(scheme: .robinson, code: "N-NSF"))
        #expect(morph("Robinson:N-NSF")?.scheme == .robinson, "the scheme's name in any case")
        #expect(morph("oshm:HVqp3ms") == MorphologyCode(scheme: .oshm, code: "HVqp3ms"))
        #expect(morph("packard:C") == MorphologyCode(scheme: .packard, code: "C"))
        #expect(morph("strongMorph:TH8799") == MorphologyCode(scheme: .strongsMorph, code: "8799", language: "H"))
        #expect(morph("strongMorph:TG5719") == MorphologyCode(scheme: .strongsMorph, code: "5719", language: "G"))
        #expect(morph("He,Ncmsa") == MorphologyCode(scheme: .unfoldingWord, code: "Ncmsa", language: "He"))
        #expect(morph("Gr,V,IAA3,,S,") == MorphologyCode(scheme: .unfoldingWord, code: "V,IAA3,,S,", language: "Gr"))
        #expect(morph("x-other:abc") == MorphologyCode(scheme: .other("x-other"), code: "abc"))
        #expect(morph("N-NSF") == MorphologyCode(scheme: .other(""), code: "N-NSF"))
        #expect(morph("") == nil)
    }

    @Test func aMorphologyCodeGivesBackTheTokenItCameFrom() {
        for token in ["robinson:N-NSF", "oshm:HVqp3ms", "strongMorph:TH8799", "He,Ncmsa", "x-other:abc", "N-NSF", "strongMorph:odd"] {
            #expect(morph(token)?.token == token, "\(token)")
        }
        #expect(morph("Robinson:N-NSF")?.token == "robinson:N-NSF")
    }

    @Test func aWordsLemmaAndMorphologyAreSplitIntoValues() {
        let data = LexicalData.parse(lemma: "lemma.TR:και strong:G2532 strong:G0846", morph: "robinson:CONJ robinson:P-GSM")
        #expect(data.strongs == [StrongsNumber(language: .greek, number: 2532), StrongsNumber(language: .greek, number: 846)])
        #expect(data.morphology == [MorphologyCode(scheme: .robinson, code: "CONJ"), MorphologyCode(scheme: .robinson, code: "P-GSM")])
        #expect(data.unrecognised == ["lemma.TR:και"], "nothing a type does not cover is dropped")
        #expect(data.lemmaText == "strong:G2532 strong:G846 lemma.TR:και")
        #expect(data.morphText == "robinson:CONJ robinson:P-GSM")
        let none = LexicalData.parse(lemma: nil, morph: nil)
        #expect(none.isEmpty && none.lemmaText == nil && none.morphText == nil)
    }

    @Test func theModelsJSONRoundTrips() throws {
        let model = ScriptureText(text: "1In<H7225>(N)", spans: [
            .init(start: 0, length: 1, attribute: .verseNumber(1)),
            .init(start: 1, length: 2, attribute: .word(LexicalData.parse(lemma: "strong:H7225 lemma.x:y", morph: "He,Ncmsa"))),
            .init(start: 3, length: 7, attribute: .strongs(StrongsNumber(language: .hebrew, number: 7225))),
            .init(start: 10, length: 3, attribute: .morph(MorphologyCode(scheme: .strongsMorph, code: "8799", language: "H"))),
        ])
        let copy = try JSONDecoder().decode(ScriptureText.self, from: try JSONEncoder().encode(model))
        #expect(copy == model)
    }
}
