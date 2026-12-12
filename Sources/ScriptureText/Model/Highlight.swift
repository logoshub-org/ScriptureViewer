// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

// Highlights as data (plan D38): the host says *what* is marked and *how it is named*; the
// platform view decides how a style looks. A highlight never changes the text or its offsets, so
// it can be added and removed without rebuilding the attributed string. Two things are marked
// today: a bookmarked verse (in the colour of the bookmark's folder, which is the user's data, not
// the theme's) and the words a search found, whose ranges the host gives: nothing here looks for words.

import Foundation

/// How a highlight is named. `name` is semantic ("search", "bookmark"); `colour` is set only
/// where the user chose one (a bookmark folder's `#RRGGBB`).
public struct HighlightStyle: Hashable, Sendable, Codable {
    public var name: String
    public var colour: String?

    public init(name: String, colour: String? = nil) {
        self.name = name
        self.colour = colour
    }

    public static let search = HighlightStyle(name: "search")
    public static func bookmark(colour: String?) -> HighlightStyle { HighlightStyle(name: "bookmark", colour: colour) }
}

public struct Highlight: Equatable, Sendable {

    public enum Target: Equatable, Sendable {
        /// A verse: its number and its text.
        case verse(Int)
        /// A range of UTF-16 offsets in the text on show (what a search found, which is not saved).
        case range(start: Int, length: Int)
    }

    public var target: Target
    public var style: HighlightStyle

    public init(_ target: Target, style: HighlightStyle) {
        self.target = target
        self.style = style
    }
}

/// A highlight resolved against one text: where to paint, in UTF-16 offsets.
public struct ResolvedHighlight: Equatable, Sendable {
    public var start: Int
    public var length: Int
    public var style: HighlightStyle

    public init(start: Int, length: Int, style: HighlightStyle) {
        self.start = start
        self.length = length
        self.style = style
    }
}

extension ScriptureText {

    /// The ranges to paint for `highlights`. A verse highlight covers the verse's number and its
    /// text, so the verse reads as one marked piece (0.4.1; before, the number was left out); a
    /// verse the text does not hold, and a range outside the text, are ignored.
    public func resolve(_ highlights: [Highlight]) -> [ResolvedHighlight] {
        let count = CodePoints.utf16Length(text)
        var result: [ResolvedHighlight] = []
        for highlight in highlights {
            switch highlight.target {
            case .verse(let number):
                // A verse of a bridge highlights the whole bridge, whose marker carries its first verse; a verse in
                // parts (14a, 14b) highlights every part.
                for verse in verses where verse.contains(verse: number) {
                    var start = verse.start
                    let end = verse.start + verse.length
                    // From the verse number marker, which starts where the verse does; a break or space before it is not painted.
                    while start < end, isBreakOrSpace(atUTF16Offset: start) { start += 1 }
                    if end > start { result.append(.init(start: start, length: end - start, style: highlight.style)) }
                }
            case .range(let start, let length):
                guard start >= 0, length > 0, start + length <= count else { continue }
                result.append(.init(start: start, length: length, style: highlight.style))
            }
        }
        return result
    }

    private func isBreakOrSpace(atUTF16Offset offset: Int) -> Bool {
        #if SKIP
        // SKIP INSERT: return offset >= 0 && offset < text.length && (text[offset] == ' ' || text[offset] == '\n')
        return false
        #else
        let u = text.utf16
        guard let index = u.index(u.startIndex, offsetBy: offset, limitedBy: u.endIndex), index < u.endIndex else { return false }
        let unit = u[index]
        return unit == 0x20 || unit == 0x0A
        #endif
    }
}
