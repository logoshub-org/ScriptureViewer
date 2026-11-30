// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// What a reader asks of a Bible's search index (`ScriptureSearchIndex`): the words or phrases typed, how they combine, and whether
// they are Strong's numbers; and the folding both the index and a query use, so that a word matches however it is cased.
// Text is walked by code point (`CodePoints`), never by `String.Index`, so that Skip transpiles it (plan D158).

import Foundation
import ScriptureText

public struct ScriptureSearchQuery: Equatable, Sendable {

    public enum Mode: Equatable, Sendable {
        /// Every component in the verse.
        case allWords
        /// Any component in the verse.
        case anyWord
        /// All that was typed, as one phrase.
        case exactPhrase
    }

    public var mode: Mode
    /// Each a word, or a phrase that was typed in quotes (without its quotes).
    public var components: [String]
    /// The components are Strong's numbers ("H0430", "G3056", "430"); a component that is not one is looked for as a word.
    public var strongs: Bool
    /// A word matches any word that begins with it ("bless" finds "blessed"); phrases and Strong's numbers are taken whole.
    public var prefix: Bool

    public init(mode: Mode = .allWords, components: [String], strongs: Bool = false, prefix: Bool = false) {
        self.mode = mode
        self.components = components
        self.strongs = strongs
        self.prefix = prefix
    }

    /// What a reader typed, split at spaces; a phrase in quotes is one component. Wildcards ("*") are dropped: `prefix` says the same.
    public static func typed(_ text: String, mode: Mode = .allWords, strongs: Bool = false, prefix: Bool = false) -> ScriptureSearchQuery {
        var components: [String] = []
        var current: [Int] = []
        var quoted = false
        func close() {
            if !current.isEmpty { components.append(CodePoints.string(current)) }
            current = []
        }
        for code in CodePoints.of(text) {
            if code == 0x22 || code == 0x201C || code == 0x201D {   // " “ ”
                close()
                quoted = !quoted
            } else if code == 0x2A {                                   // *
                continue
            } else if !quoted && CodePoints.isWhiteSpace(code) {
                close()
            } else {
                current.append(code)
            }
        }
        close()
        return ScriptureSearchQuery(mode: mode, components: components, strongs: strongs, prefix: prefix)
    }

    /// A Strong's number's key in an index: its language letter ("H" or "G", or none) and its number without leading zeros
    /// ("strong:H0430" and "H430" are both "H430"; "430" is "430"). Nil for anything that is not a Strong's number.
    public static func strongsKey(_ raw: String) -> String? {
        let codes = CodePoints.of(raw)
        var letter = ""
        var index = 0
        // after "strong:" and the like
        var k = 0
        while k < codes.count {
            if codes[k] == 0x3A { index = k + 1 }
            k += 1
        }
        if index < codes.count {
            let c = codes[index]
            if c == 0x48 || c == 0x68 { letter = "H"; index += 1 }        // H h
            else if c == 0x47 || c == 0x67 { letter = "G"; index += 1 }   // G g
        }
        var digits = 0
        var seen = false
        while index < codes.count, codes[index] >= 0x30, codes[index] <= 0x39 {
            digits = digits * 10 + (codes[index] - 0x30)
            seen = true
            index += 1
        }
        // a letter after the number (H0430a) is a sense of it; anything else means this is not a Strong's number
        if !seen { return nil }
        while index < codes.count {
            let c = codes[index]
            let isLetter = (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A)
            if !isLetter { return nil }
            index += 1
        }
        return letter + String(digits)
    }
}

/// How words are compared: the same folding for the index and a query.
public enum ScriptureSearchText {

    /// The words of `text` as the index keeps them: lower-cased; punctuation, symbols and format characters trimmed from each word's
    /// edges (as the reader's word anchors are); split at white space; and each ideograph a word of its own, as the reader counts them.
    public static func words(_ text: String) -> [String] {
        var words: [String] = []
        var current: [Int] = []
        func close() {
            // trim the edges
            var start = 0
            var end = current.count
            while start < end && isEdge(current[start]) { start += 1 }
            while end > start && isEdge(current[end - 1]) { end -= 1 }
            if start < end { words.append(CodePoints.string(current, start, end).lowercased()) }
            current = []
        }
        for code in CodePoints.of(text) {
            if CodePoints.isWhiteSpace(code) || isSeparator(code) {
                close()
            } else if CodePoints.isIdeographic(code) {
                close()
                current = [code]
                close()
            } else {
                current.append(code)
            }
        }
        close()
        return words
    }

    /// Splits words without being part of one, as the reader's word anchors do: em and en dashes, the Hebrew maqaf, Unicode space
    /// separators.
    static func isSeparator(_ code: Int) -> Bool {
        if code >= 0x2012 && code <= 0x2015 { return true }
        if code == 0x2E3A || code == 0x2E3B || code == 0x05BE { return true }
        return CodePoints.isSpaceSeparator(code)
    }

    static func isEdge(_ code: Int) -> Bool {
        CodePoints.isPunctuation(code) || CodePoints.isSymbol(code) || CodePoints.isFormat(code)
    }
}
