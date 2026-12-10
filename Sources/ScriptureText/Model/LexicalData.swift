// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

// A word's lexical data as values (PocketSword plan D229, D264; `ScriptureTextModel.md`, "Typed Strong's numbers and morphology"):
// Strong's numbers, morphology codes with their scheme, and the lemma tokens no type covers. The sources write them as text
// (`strong:H07225`, `robinson:N-NSF`, GBF's `<WTG5719>`, USFM's `x-morph="He,Ncmsa"`); the parser (the host's library since 0.4.0,
// which hands them over typed, in encoded text) parses that text once, and every reader of the model gets values. Each type also
// gives back a token in the form the sources write (`token`), which the test digests use; a leading zero is not kept (`H07225`
// comes back as `strong:H7225`).

import Foundation

/// A Strong's number: G3056, H7225, H1234a.
public struct StrongsNumber: Hashable, Sendable, Codable {

    public enum Language: Hashable, Sendable {
        case greek, hebrew
    }

    /// Nil when the source gives bare digits (some ThML), which may be either language.
    public var language: Language?
    /// 7225: leading zeros are not part of the number.
    public var number: Int
    /// The letter some lexicons add for a sense of the number ("a" in H1234a); nil when there is none.
    public var suffix: String?

    public init(language: Language?, number: Int, suffix: String? = nil) {
        self.language = language
        self.number = number
        self.suffix = (suffix?.isEmpty ?? true) ? nil : suffix
    }

    /// A Strong's number from the text a source writes: `strong:H07225`, `strongs:G3056`, `H7225`, `h7225`, `G 976`, `3056`,
    /// `H1234a`. A scheme other than `strong` or `strongs` (`lemma.TR:και`), no digits, or anything but letters after the digits
    /// gives nil.
    public static func parse(_ token: String) -> StrongsNumber? {
        let codes = CodePoints.of(token)
        var index = 0
        var colon = -1
        var k = 0
        while k < codes.count {
            if codes[k] == 0x3A { colon = k; break }
            k += 1
        }
        if colon >= 0 {
            let scheme = CodePoints.string(codes, 0, colon).lowercased()
            guard scheme == "strong" || scheme == "strongs" else { return nil }
            index = colon + 1
        }
        while index < codes.count && codes[index] == 0x20 { index += 1 }
        var language: Language? = nil
        if index < codes.count {
            let c = codes[index]
            if c == 0x48 || c == 0x68 { language = Language.hebrew; index += 1 }       // H h
            else if c == 0x47 || c == 0x67 { language = Language.greek; index += 1 }   // G g
        }
        while index < codes.count && codes[index] == 0x20 { index += 1 }
        var number = 0
        var digits = 0
        while index < codes.count && codes[index] >= 0x30 && codes[index] <= 0x39 {
            number = number * 10 + (codes[index] - 0x30)
            digits += 1
            index += 1
        }
        guard digits > 0, digits <= 9 else { return nil }
        let suffixStart = index
        while index < codes.count {
            let c = codes[index]
            guard (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) else { return nil }
            index += 1
        }
        return StrongsNumber(language: language, number: number,
                             suffix: suffixStart < codes.count ? CodePoints.string(codes, suffixStart, codes.count) : nil)
    }

    /// "H7225", "G3056", "3056" (no language), "H1234a": for showing. A key for a particular lexicon belongs to its host.
    public var display: String {
        var result = ""
        if let language { result = language == Language.hebrew ? "H" : "G" }
        result += String(number)
        if let suffix { result += suffix }
        return result
    }

    /// "strong:H7225", as OSIS writes it (without leading zeros).
    public var token: String { "strong:" + display }

    // JSON (0.4.1): {"language": "hebrew", "number": 7225, "suffix": "a"}; `language` ("greek" or "hebrew") and `suffix` may be
    // left out.
    private enum CodingKeys: String, CodingKey { case language, number, suffix }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let name = try container.decodeIfPresent(String.self, forKey: CodingKeys.language)
        var language: Language? = nil
        if name == "greek" { language = Language.greek }
        if name == "hebrew" { language = Language.hebrew }
        if name != nil && language == nil {
            throw DecodingError.dataCorruptedError(forKey: CodingKeys.language, in: container,
                                                   debugDescription: "a Strong's language is greek or hebrew")
        }
        let suffix = try container.decodeIfPresent(String.self, forKey: CodingKeys.suffix)
        self.language = language
        self.number = try container.decode(Int.self, forKey: CodingKeys.number)
        self.suffix = (suffix?.isEmpty ?? true) ? nil : suffix
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if let language { try container.encode(language == Language.hebrew ? "hebrew" : "greek", forKey: CodingKeys.language) }
        try container.encode(number, forKey: CodingKeys.number)
        try container.encodeIfPresent(suffix, forKey: CodingKeys.suffix)
    }

    /// Whether this is the same number as `other` for a search: the same number, and the same language where both name one. A
    /// suffix (a sense of the number) does not count, so H1234a is found by H1234.
    public func matches(_ other: StrongsNumber) -> Bool {
        guard number == other.number else { return false }
        guard let language, let otherLanguage = other.language else { return true }
        return language == otherLanguage
    }
}

/// A morphology code and the scheme it belongs to.
public struct MorphologyCode: Hashable, Sendable, Codable {

    public enum Scheme: Hashable, Sendable {
        /// Robinson's Greek codes (`robinson:N-NSF`).
        case robinson
        /// The Open Scriptures Hebrew morphology (`oshm:HVqp3ms`).
        case oshm
        /// Packard's Greek codes (`packard:…`).
        case packard
        /// Strong's tense numbers (`strongMorph:TH8799`, GBF's `<WTH8799>`): the code is the number, the language its letter.
        case strongsMorph
        /// unfoldingWord's codes, as eBible's USFM writes them with no scheme (`x-morph="He,Ncmsa"`): the language before the
        /// comma, the code after it.
        case unfoldingWord
        /// Any other scheme, by its name as written; "" when the source names none.
        case other(String)

        /// The name the sources write before the colon ("robinson", "strongMorph"); "unfoldingWord" for unfoldingWord's codes,
        /// which are written without one.
        public var name: String {
            switch self {
            case .robinson: return "robinson"
            case .oshm: return "oshm"
            case .packard: return "packard"
            case .strongsMorph: return "strongMorph"
            case .unfoldingWord: return "unfoldingWord"
            case .other(let name): return name
            }
        }

        /// The scheme a source's name stands for, ignoring case.
        public init(name: String) {
            switch name.lowercased() {
            case "robinson": self = Scheme.robinson
            case "oshm": self = Scheme.oshm
            case "packard": self = Scheme.packard
            case "strongmorph": self = Scheme.strongsMorph
            case "unfoldingword": self = Scheme.unfoldingWord
            default: self = Scheme.other(name)
            }
        }
    }

    public var scheme: Scheme
    /// "N-NSF", "HVqp3ms", "8799", "Ncmsa".
    public var code: String
    /// The language where the code names it, as the source writes it: "He" in `He,Ncmsa`, "H" in `TH8799`.
    public var language: String?

    public init(scheme: Scheme, code: String, language: String? = nil) {
        self.scheme = scheme
        self.code = code
        self.language = (language?.isEmpty ?? true) ? nil : language
    }

    /// A code from the text a source writes: `robinson:N-NSF`, `oshm:HVqp3ms`, `strongMorph:TH8799` (code 8799, language H),
    /// `He,Ncmsa` (unfoldingWord, language He), `N-NSF` (no scheme: `other("")`). Nil for an empty token.
    public static func parse(_ token: String) -> MorphologyCode? {
        let codes = CodePoints.of(token)
        guard !codes.isEmpty else { return nil }
        var colon = -1
        var k = 0
        while k < codes.count {
            if codes[k] == 0x3A { colon = k; break }
            k += 1
        }
        if colon > 0 {
            let scheme = Scheme(name: CodePoints.string(codes, 0, colon))
            let value = CodePoints.string(codes, colon + 1, codes.count)
            if scheme == Scheme.strongsMorph {
                // TH8799, TG5719: T, the language letter, the number
                let v = CodePoints.of(value)
                if v.count >= 3, v[0] == 0x54, v[1] == 0x47 || v[1] == 0x48, v[2] >= 0x30 && v[2] <= 0x39 {
                    return MorphologyCode(scheme: scheme, code: CodePoints.string(v, 2, v.count), language: CodePoints.string(v, 1, 2))
                }
            }
            return MorphologyCode(scheme: scheme, code: value)
        }
        // unfoldingWord's "He,Ncmsa": a language of two letters, a comma, the code
        if codes.count > 3, codes[2] == 0x2C, Self.isLetter(codes[0]), Self.isLetter(codes[1]) {
            return MorphologyCode(scheme: Scheme.unfoldingWord, code: CodePoints.string(codes, 3, codes.count),
                                  language: CodePoints.string(codes, 0, 2))
        }
        return MorphologyCode(scheme: Scheme.other(""), code: token)
    }

    /// The code as the sources write it: "robinson:N-NSF", "strongMorph:TH8799", "He,Ncmsa", or the bare code for no scheme.
    public var token: String {
        switch scheme {
        case .strongsMorph:
            return language.map { "strongMorph:T" + $0 + code } ?? "strongMorph:" + code
        case .unfoldingWord:
            return language.map { $0 + "," + code } ?? code
        case .other(let name):
            return name.isEmpty ? code : name + ":" + code
        default:
            return scheme.name + ":" + code
        }
    }

    // JSON (0.4.1): {"scheme": "robinson", "code": "N-NSF", "language": "He"}; the scheme by its name (`Scheme.name`: "robinson",
    // "oshm", "packard", "strongMorph", "unfoldingWord", or any other), "" or left out for none; `language` may be left out.
    private enum CodingKeys: String, CodingKey { case scheme, code, language }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let language = try container.decodeIfPresent(String.self, forKey: CodingKeys.language)
        self.scheme = Scheme(name: try container.decodeIfPresent(String.self, forKey: CodingKeys.scheme) ?? "")
        self.code = try container.decode(String.self, forKey: CodingKeys.code)
        self.language = (language?.isEmpty ?? true) ? nil : language
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(scheme.name, forKey: CodingKeys.scheme)
        try container.encode(code, forKey: CodingKeys.code)
        try container.encodeIfPresent(language, forKey: CodingKeys.language)
    }

    private static func isLetter(_ c: Int) -> Bool { (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) }
}

/// What a word carries: zero or more Strong's numbers and morphology codes, and the lemma tokens neither covers, kept as they came
/// (`lemma.TR:και`, `lemma.usfm:λόγος`).
public struct LexicalData: Hashable, Sendable, Codable {
    public var strongs: [StrongsNumber]
    public var morphology: [MorphologyCode]
    public var unrecognised: [String]

    public init(strongs: [StrongsNumber] = [], morphology: [MorphologyCode] = [], unrecognised: [String] = []) {
        self.strongs = strongs
        self.morphology = morphology
        self.unrecognised = unrecognised
    }

    /// The data in the text the sources write: `lemma` and `morph` as OSIS's attributes hold them, tokens separated by spaces.
    public static func parse(lemma: String?, morph: String?) -> LexicalData {
        var strongs: [StrongsNumber] = []
        var unrecognised: [String] = []
        if let lemma {
            for token in CodePoints.split(lemma, separator: " ") where !token.isEmpty {
                if let number = StrongsNumber.parse(token) { strongs.append(number) } else { unrecognised.append(token) }
            }
        }
        var morphology: [MorphologyCode] = []
        if let morph {
            for token in CodePoints.split(morph, separator: " ") where !token.isEmpty {
                if let code = MorphologyCode.parse(token) { morphology.append(code) }
            }
        }
        return LexicalData(strongs: strongs, morphology: morphology, unrecognised: unrecognised)
    }

    public var isEmpty: Bool { strongs.isEmpty && morphology.isEmpty && unrecognised.isEmpty }

    /// The lemma tokens, Strong's numbers first: "strong:H7225 lemma.TR:και"; nil when there are none.
    public var lemmaText: String? {
        let tokens = strongs.map { $0.token } + unrecognised
        return tokens.isEmpty ? nil : tokens.joined(separator: " ")
    }

    /// The morphology tokens: "robinson:N-NSF"; nil when there are none.
    public var morphText: String? {
        morphology.isEmpty ? nil : morphology.map { $0.token }.joined(separator: " ")
    }

    // JSON (0.4.1): {"strongs": [...], "morphology": [...], "unrecognised": [...]}, each may be left out.
    private enum CodingKeys: String, CodingKey { case strongs, morphology, unrecognised }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.strongs = try container.decodeIfPresent([StrongsNumber].self, forKey: CodingKeys.strongs) ?? []
        self.morphology = try container.decodeIfPresent([MorphologyCode].self, forKey: CodingKeys.morphology) ?? []
        self.unrecognised = try container.decodeIfPresent([String].self, forKey: CodingKeys.unrecognised) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if !strongs.isEmpty { try container.encode(strongs, forKey: CodingKeys.strongs) }
        if !morphology.isEmpty { try container.encode(morphology, forKey: CodingKeys.morphology) }
        if !unrecognised.isEmpty { try container.encode(unrecognised, forKey: CodingKeys.unrecognised) }
    }
}

// The enums' own Codable is Swift's synthesised one, kept for iOS code that encodes one alone (Skip synthesises Codable only for enums
// with raw values). In the model's JSON the structs above write them by name, on both platforms.
#if !SKIP
extension StrongsNumber.Language: Codable {}
extension MorphologyCode.Scheme: Codable {}
#endif
