// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

import Foundation
import Testing
@testable import ScriptureText

// The presentation-rules layer (plan D41), tested on hand-built text so it
// needs no parser: this is the part both platforms share.

struct ScriptureStyleSheetTests {

    @Test func theClassicSheetDefinesEveryRole() {
        for role in ParagraphRole.allCases {
            #expect(ScriptureStyleSheet.classic.blocks[role] != nil, "\(role)")
        }
    }

    @Test func poetryIsIndentedByLevel() {
        let sheet = ScriptureStyleSheet.classic
        let levels = [ParagraphRole.q1, .q2, .q3, .q4].map { sheet.block(for: $0).firstLineIndent }
        #expect(levels == levels.sorted() && Set(levels).count == 4)
        #expect(sheet.block(for: .q1).firstLineIndent < sheet.block(for: .q2).firstLineIndent)
        #expect(sheet.block(for: .qr).alignment == .trailing)
        #expect(sheet.block(for: .mt1).alignment == .center)
        #expect(sheet.block(for: .s1).bold)
    }

    @Test func aMissingRoleFallsBackToPlainParagraphRules() {
        var sheet = ScriptureStyleSheet.classic
        sheet.blocks[.ip] = nil
        #expect(sheet.block(for: .ip) == ScriptureStyleSheet.Block())
    }

    @Test func aHostCanOverrideASingleRole() {
        var sheet = ScriptureStyleSheet.classic
        sheet.blocks[.q1] = .init(firstLineIndent: 2, wrapIndent: 2)
        #expect(sheet.block(for: .q1).wrapIndent == 2)
        #expect(sheet.block(for: .q2) == ScriptureStyleSheet.classic.block(for: .q2))
    }

    // MARK: Codable

    @Test func theSheetRoundTripsThroughJSONWithRolesKeyedByUSFMName() throws {
        let data = try JSONEncoder().encode(ScriptureStyleSheet.classic)
        let json = try #require(String(data: data, encoding: .utf8))
        #expect(json.contains("\"q1\"") && json.contains("\"s1\""))
        #expect(try JSONDecoder().decode(ScriptureStyleSheet.self, from: data) == .classic)
    }

    @Test func unknownRoleNamesInASheetAreIgnored() throws {
        var object = try #require(JSONSerialization.jsonObject(
            with: JSONEncoder().encode(ScriptureStyleSheet.classic)) as? [String: Any])
        var blocks = try #require(object["blocks"] as? [String: Any])
        blocks["zz-future-role"] = blocks["q1"]
        object["blocks"] = blocks
        let data = try JSONSerialization.data(withJSONObject: object)
        #expect(try JSONDecoder().decode(ScriptureStyleSheet.self, from: data) == .classic)
    }

    // MARK: Resolution

    private func chapter(_ blocks: [(ParagraphRole, Int, Int)], length: Int = 100) -> ScriptureText {
        ScriptureText(text: String(repeating: "x", count: length),
                      spans: blocks.map { .init(start: $0.1, length: $0.2, attribute: .block($0.0)) })
    }

    @Test func resolvedBlocksCarryTheirRulesInOrder() {
        let m = chapter([(.s1, 0, 10), (.q1, 11, 20), (.qr, 32, 5)])
        let resolved = ScriptureStyleSheet.classic.resolveBlocks(in: m)
        #expect(resolved.map(\.role) == [.s1, .q1, .qr])
        #expect(resolved.map(\.start) == [0, 11, 32])
        #expect(resolved[1].style == ScriptureStyleSheet.classic.block(for: .q1))
    }

    @Test func consecutiveHeadingsOfTheSameRoleHaveNoGapBetweenThem() {
        // ethnosdev/scripture: "don't add vertical space between consecutive same title headings".
        let m = chapter([(.s1, 0, 10), (.s1, 11, 10), (.s2, 22, 5), (.s1, 28, 5)])
        let blocks = ScriptureStyleSheet.classic.resolveBlocks(in: m)
        let s1 = ScriptureStyleSheet.classic.block(for: .s1)
        #expect(blocks.map(\.spaceBefore) == [s1.spaceBefore, 0, 0, 0])
        // The two s1 touch; where the role changes there is one gap, carried below the first.
        #expect(blocks.map(\.spaceAfter) == [0, s1.spaceAfter, s1.spaceAfter, s1.spaceAfter])
    }

    @Test func betweenDifferentBlocksTheGapIsTheLargerOfTheTwoNotTheirSum() {
        var sheet = ScriptureStyleSheet.classic
        sheet.blocks[.s1] = .init(spaceBefore: 0.4, spaceAfter: 0.9)
        sheet.blocks[.q1] = .init(spaceBefore: 0.5)
        let blocks = sheet.resolveBlocks(in: chapter([(.s1, 0, 5), (.q1, 6, 5)]))
        #expect(blocks[0].spaceAfter == 0.9)
        #expect(blocks[1].spaceBefore == 0)
    }

    @Test func everyHeadingRoleIsLeftAlignedLikeTheLegacyWebView() {
        for role in [ParagraphRole.cl, .ms1, .mr, .s1, .r, .d, .qa] {   // only the book titles (mt1…) are centred
            let block = ScriptureStyleSheet.classic.block(for: role)
            #expect(block.alignment == .leading, "\(role)")
            #expect(block.bold || block.italic, "\(role)")
        }
        #expect(ScriptureStyleSheet.classic.block(for: .mr).bold)
        #expect(ScriptureStyleSheet.classic.block(for: .r).bold)
    }

    /// The heading levels look different from each other (0.5.0): the book's title larger than a major section, a major section
    /// larger than a section, a second-level section bold italic beside the first's bold and the third's italic; a psalm's title is
    /// italic, part of the psalm rather than a heading.
    @Test func theHeadingLevelsAreToldApart() {
        let sheet = ScriptureStyleSheet.classic
        #expect(sheet.block(for: .mt1).sizeScale > sheet.block(for: .ms1).sizeScale)
        #expect(sheet.block(for: .ms1).sizeScale > sheet.block(for: .s1).sizeScale)
        let (s1, s2, s3) = (sheet.block(for: .s1), sheet.block(for: .s2), sheet.block(for: .s3))
        #expect(s1.bold && !s1.italic)
        #expect(s2.bold && s2.italic)
        #expect(!s3.bold && s3.italic)
        #expect(sheet.block(for: .d).italic && !sheet.block(for: .d).bold)
    }

    /// A sheet saved before 0.5.0: its roles `mt`, `ms` and `io` are `mt1`, `ms1` and `io1`, and superscript and ruby take their
    /// defaults.
    @Test func aSheetSavedBefore050StillLoads() throws {
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(ScriptureStyleSheet.classic)) as? [String: Any])
        object.removeValue(forKey: "superscript")
        object.removeValue(forKey: "rubyScale")
        var blocks = try #require(object["blocks"] as? [String: Any])
        let centred = try #require(blocks["pc"])
        for (old, new) in [("mt", "mt1"), ("ms", "ms1"), ("io", "io1")] {
            blocks[old] = centred
            blocks.removeValue(forKey: new)
        }
        object["blocks"] = blocks
        let sheet = try JSONDecoder().decode(ScriptureStyleSheet.self, from: JSONSerialization.data(withJSONObject: object))
        for role in [ParagraphRole.mt1, .ms1, .io1] { #expect(sheet.block(for: role).alignment == .center, "\(role)") }
        #expect(sheet.superscript == ScriptureStyleSheet.defaultSuperscript)
        #expect(sheet.rubyScale == 0.5)
    }

    /// Where both are there, the numbered name wins.
    @Test func aNumberedRoleNameWinsOverItsOldName() throws {
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(ScriptureStyleSheet.classic)) as? [String: Any])
        var blocks = try #require(object["blocks"] as? [String: Any])
        blocks["mt"] = blocks["pr"]
        object["blocks"] = blocks
        let sheet = try JSONDecoder().decode(ScriptureStyleSheet.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(sheet == .classic)
    }

    /// USFM 3's distinguishing traits (USFM 3.0.11's style sheet), as the classic sheet takes them.
    @Test func theNewRolesLookAsUSFMSays() {
        let sheet = ScriptureStyleSheet.classic
        #expect(sheet.block(for: .pc).alignment == .center && sheet.block(for: .qc).alignment == .center)
        #expect(sheet.block(for: .pr).alignment == .trailing && sheet.block(for: .cls).alignment == .trailing)
        let indents = [ParagraphRole.pi1, .pi2, .pi3].map { sheet.block(for: $0).firstLineIndent }
        #expect(indents == [1, 2, 3])
        #expect(sheet.block(for: .ph1).firstLineIndent < sheet.block(for: .ph1).wrapIndent)   // hanging
        #expect(sheet.block(for: .m) == ScriptureStyleSheet.Block())
        #expect(sheet.block(for: .s3).italic && sheet.block(for: .iq1).italic)
    }

    @Test func aSheetSavedWithoutSpaceAfterOrDivineNameScaleStillLoads() throws {
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(ScriptureStyleSheet.classic)) as? [String: Any])
        object.removeValue(forKey: "divineNameScale")
        var blocks = try #require(object["blocks"] as? [String: [String: Any]])
        for key in blocks.keys { blocks[key]?.removeValue(forKey: "spaceAfter") }
        object["blocks"] = blocks
        let sheet = try JSONDecoder().decode(ScriptureStyleSheet.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(sheet.divineNameScale == 0.85)
        #expect(sheet.block(for: .s1).spaceAfter == 0)
    }

    @Test func aGapOfTextBetweenSameRoleBlocksKeepsTheSpace() {
        let m = chapter([(.s1, 0, 10), (.s1, 40, 10)])      // prose lies between
        let space = ScriptureStyleSheet.classic.resolveBlocks(in: m).map(\.spaceBefore)
        #expect(space[1] == ScriptureStyleSheet.classic.block(for: .s1).spaceBefore)
    }

    @Test func nonBlockSpansAreIgnored() {
        let m = ScriptureText(text: "abc", spans: [.init(start: 0, length: 3, attribute: .italic)])
        #expect(ScriptureStyleSheet.classic.resolveBlocks(in: m).isEmpty)
    }
}

extension ScriptureStyleSheetTests {
    @Test func aWrappedLineOfPoetryOrAListIsFlushWithItsFirstLine() {
        for role in [ParagraphRole.q1, .q2, .q3, .q4, .qm1, .qm2, .qm3, .li1, .li2, .li3, .li4, .lim1, .io1, .iq1] {
            let block = ScriptureStyleSheet.classic.block(for: role)
            #expect(block.wrapIndent == block.firstLineIndent, "\(role)")
        }
    }
}
