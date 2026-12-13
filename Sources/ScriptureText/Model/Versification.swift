// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

// A versification as plain data: its books in canonical order, each with the number of verses in each chapter (plan D79, D81). The app
// fills one from SWORD's versification systems, or from a USFM Bible's own chapters and verses. No verse is converted from one system to
// another (eBiblia's decision E49).

/// The books of a versification and the verses in each chapter.
public struct Versification: Equatable, Sendable, Codable {

    public enum Testament: String, Equatable, Sendable, Codable {
        case old, new
    }

    public struct Book: Equatable, Sendable, Codable {
        /// The name the reader sees ("Genesis").
        public var name: String
        /// The OSIS book id ("Gen").
        public var osisID: String
        /// The number of verses in each chapter, first chapter first; its count is the number of chapters.
        public var versesPerChapter: [Int]
        public var testament: Testament

        public init(name: String, osisID: String, versesPerChapter: [Int], testament: Testament) {
            self.name = name
            self.osisID = osisID
            self.versesPerChapter = versesPerChapter
            self.testament = testament
        }

        public var chapterCount: Int { versesPerChapter.count }

        /// The verses in a chapter (from 1); 0 for a chapter the book does not have.
        public func verseCount(ofChapter chapter: Int) -> Int {
            versesPerChapter.indices.contains(chapter - 1) ? versesPerChapter[chapter - 1] : 0
        }
    }

    /// The system's name ("KJV", "NRSV", "English").
    public var name: String
    public var books: [Book]

    public init(name: String, books: [Book]) {
        self.name = name
        self.books = books
    }

    /// The index of the book with this name or OSIS id.
    public func bookIndex(named name: String) -> Int? {
        if let exact = books.firstIndex(where: { $0.name == name || $0.osisID == name }) { return exact }
        // a name written another common way: digits for the Roman numerals ("1 Corinthians" for "I Corinthians"), and "Revelation"
        // for "Revelation of John" (0.2.14)
        let plain = Self.plainBookName(name)
        return books.firstIndex { Self.plainBookName($0.name) == plain }
    }

    /// A book's name with a leading Roman numeral as a digit ("III John" is "3 John") and without " of John" ("Revelation of John" is
    /// "Revelation"): the way many apps and readers write them.
    static func plainBookName(_ name: String) -> String {
        var plain = name
        if plain.hasPrefix("III ") {
            plain = "3 " + String(plain.dropFirst(4))
        } else if plain.hasPrefix("II ") {
            plain = "2 " + String(plain.dropFirst(3))
        } else if plain.hasPrefix("I ") {
            plain = "1 " + String(plain.dropFirst(2))
        }
        if plain.hasSuffix(" of John") { plain = String(plain.dropLast(8)) }
        return plain
    }
}
