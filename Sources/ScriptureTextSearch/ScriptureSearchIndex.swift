// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// A Bible's search index: an inverted index, built once from the Bible's parsed chapters and kept as one text file.
//
//  • Each verse (a bridge "1-2" is one) has an ordinal, in the order the chapters were added, and keeps its words in order, folded
//    (`ScriptureSearchText.words`): a phrase is checked against them.
//  • Each word maps to the ordinals of the verses that have it; each Strong's number, as "#H430", to the verses with a word that
//    carries it. The lists are kept as text (gaps between ordinals) and read only for the words a search asks about.
//
// The words are the reader's own (the chapter's word anchors), so what a search finds is what the reader shows and marks. Built
// from `ScriptureText`, so any parser's chapters can be indexed; `USFMSearch` does it for a USFM Bible. Foundation only; walked by
// code point and index, never by `String.Index`, so that Skip transpiles it (plan D158).

import Foundation
import ScriptureText

public final class ScriptureSearchIndex: @unchecked Sendable {

    /// The file's format; an index in another is built again.
    public static let formatVersion = 1
    private static let header = "ScriptureSearchIndex"

    /// A verse as the index holds it: where it is, and its words.
    public struct Verse: Equatable, Sendable {
        /// The book's index in the Bible's versification.
        public var book: Int
        public var chapter: Int
        public var verse: Int
        /// The last verse of a bridge; nil for one verse.
        public var lastVerse: Int?
        /// The folded words, each followed by a space and the first preceded by one (" in the beginning "), so a phrase is a
        /// search for " a b ".
        var words: String
    }

    /// A verse a search found.
    public struct Hit: Equatable, Sendable {
        public var book: Int
        public var chapter: Int
        public var verse: Int
        public var lastVerse: Int?
    }

    public let verses: [Verse]
    /// Word (or "#" and a Strong's key) → the gaps between the ordinals of its verses, as text ("0,3,1,12").
    private let postings: [String: String]

    init(verses: [Verse], postings: [String: String]) {
        self.verses = verses
        self.postings = postings
    }

    /// How many different words (and Strong's numbers) the index has.
    public var termCount: Int { postings.count }

    // MARK: Building

    /// Builds an index from chapters, added in reading order.
    public final class Builder {
        private var verses: [Verse] = []
        /// Each word's ordinals, appended in place: a list copied out of the dictionary, added to and put back would be copied whole
        /// each time (in the Kotlin Skip makes, on every append), and the build would grow with the square of a common word's verses.
        private var lists: [String: OrdinalList] = [:]

        public init() {}

        /// Adds one chapter of book `book` (its index in the Bible's versification). Only the chapter's verses are indexed: a heading
        /// or an introduction before the first verse is not.
        public func add(book: Int, chapter: Int, text: ScriptureText) {
            guard !text.verses.isEmpty else { return }
            let units = CodePoints.utf16(text.text)
            // the ordinal of each of the chapter's verse ranges
            let first = verses.count
            var ordinalOfVerse: [Int: Int] = [:]
            var wordsOfRange: [[String]] = []
            var r = 0
            while r < text.verses.count {
                let range = text.verses[r]
                if ordinalOfVerse[range.verse] == nil { ordinalOfVerse[range.verse] = first + r }
                verses.append(Verse(book: book, chapter: chapter, verse: range.verse, lastVerse: range.lastVerse, words: ""))
                wordsOfRange.append([String]())
                r += 1
            }
            // the words, from the reader's word anchors (a verse in parts keeps them all on its first part)
            for anchor in text.words {
                guard let ordinal = ordinalOfVerse[anchor.verse] else { continue }
                let end = min(anchor.start + anchor.length, units.count)
                guard anchor.start >= 0, anchor.start < end else { continue }
                var slice: [Int] = []
                var u = anchor.start
                while u < end { slice.append(units[u]); u += 1 }
                for word in ScriptureSearchText.words(CodePoints.fromUTF16(slice)) {
                    wordsOfRange[ordinal - first].append(word)
                }
            }
            // the Strong's numbers, from the words that carry them
            var strongsOfRange: [Set<String>] = []
            r = 0
            while r < text.verses.count { strongsOfRange.append(Set<String>()); r += 1 }
            for span in text.spans {
                guard case .word(let lemmaOpt, _) = span.attribute, let lemma = lemmaOpt,
                      let r = Self.rangeIndex(text.verses, holding: span.start) else { continue }
                for token in ScriptureSearchText.words(lemma) {
                    if let key = ScriptureSearchQuery.strongsKey(token) { strongsOfRange[r].insert("#" + key) }
                }
            }
            r = 0
            while r < wordsOfRange.count {
                let ordinal = first + r
                let words = wordsOfRange[r]
                verses[ordinal].words = words.isEmpty ? " " : " " + words.joined(separator: " ") + " "
                var seen = Set<String>()
                for word in words where !seen.contains(word) {
                    seen.insert(word)
                    add(word, ordinal)
                }
                for key in strongsOfRange[r] { add(key, ordinal) }
                r += 1
            }
        }

        private func add(_ term: String, _ ordinal: Int) {
            if let list = lists[term] {
                list.ordinals.append(ordinal)
            } else {
                let list = OrdinalList()
                list.ordinals.append(ordinal)
                lists[term] = list
            }
        }

        /// The index of the verse range a UTF-16 offset falls in, or nil before the first.
        static func rangeIndex(_ ranges: [ScriptureText.VerseRange], holding offset: Int) -> Int? {
            var found: Int? = nil
            var r = 0
            while r < ranges.count {
                if ranges[r].start <= offset { found = r } else { break }
                r += 1
            }
            return found
        }

        public func build() -> ScriptureSearchIndex {
            var postings: [String: String] = [:]
            for (term, list) in lists { postings[term] = ScriptureSearchIndex.encode(list.ordinals) }
            return ScriptureSearchIndex(verses: verses, postings: postings)
        }
    }

    /// A word's ordinals while an index is built.
    final class OrdinalList {
        var ordinals: [Int] = []
    }

    // MARK: The file

    /// The index as text: a header with the format, the verses (book, chapter, verse, last verse or 0, words; tab-separated), then the
    /// words with their lists.
    public func encoded() -> String {
        // the lines joined once at the end: adding each to one string copies it whole each time in the Kotlin Skip makes
        var lines: [String] = [Self.header + " " + String(Self.formatVersion), "verses " + String(verses.count)]
        for v in verses {
            lines.append(String(v.book) + "\t" + String(v.chapter) + "\t" + String(v.verse) + "\t" + String(v.lastVerse ?? 0) + "\t" + v.words)
        }
        lines.append("terms " + String(postings.count))
        for term in postings.keys.sorted() { lines.append(term + "\t" + (postings[term] ?? "")) }
        lines.append("")
        return lines.joined(separator: "\n")
    }

    /// An index read from its text, or nil when it is not one, or is in another format.
    public static func decoded(_ text: String) -> ScriptureSearchIndex? {
        let lines = text.components(separatedBy: "\n")
        guard lines.count >= 2, lines[0] == header + " " + String(formatVersion) else { return nil }
        var index = 1
        guard let verseCount = count(lines[index], named: "verses") else { return nil }
        index += 1
        var verses: [Verse] = []
        while verses.count < verseCount {
            guard index < lines.count else { return nil }
            let fields = lines[index].components(separatedBy: "\t")
            guard fields.count == 5, let book = Int(fields[0]), let chapter = Int(fields[1]), let verse = Int(fields[2]),
                  let last = Int(fields[3]) else { return nil }
            verses.append(Verse(book: book, chapter: chapter, verse: verse, lastVerse: last > 0 ? last : nil, words: fields[4]))
            index += 1
        }
        guard index < lines.count, let termCount = count(lines[index], named: "terms") else { return nil }
        index += 1
        var postings: [String: String] = [:]
        while postings.count < termCount {
            guard index < lines.count else { return nil }
            let fields = lines[index].components(separatedBy: "\t")
            guard fields.count == 2 else { return nil }
            postings[fields[0]] = fields[1]
            index += 1
        }
        return ScriptureSearchIndex(verses: verses, postings: postings)
    }

    private static func count(_ line: String, named name: String) -> Int? {
        let fields = line.components(separatedBy: " ")
        guard fields.count == 2, fields[0] == name else { return nil }
        return Int(fields[1])
    }

    /// Writes the index to `url`.
    public func write(to url: URL) throws {
        try encoded().write(to: url, atomically: true, encoding: .utf8)
    }

    /// The index at `url`, or nil when there is none or it is in another format.
    public static func read(from url: URL) -> ScriptureSearchIndex? {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return decoded(text)
    }

    static func encode(_ ordinals: [Int]) -> String {
        var gaps: [String] = []
        var previous = 0
        for ordinal in ordinals {
            gaps.append(String(ordinal - previous))
            previous = ordinal
        }
        return gaps.joined(separator: ",")
    }

    static func decode(_ text: String) -> [Int] {
        var out: [Int] = []
        var value = 0
        var total = 0
        var any = false
        for code in CodePoints.of(text) {
            if code == 0x2C {
                total += value
                out.append(total)
                value = 0
                any = false
            } else {
                value = value * 10 + (code - 0x30)
                any = true
            }
        }
        if any { out.append(total + value) }
        return out
    }

    // MARK: Searching

    /// The verses that match `query`, in reading order; only those in `books` (indexes in the Bible's versification) when given.
    public func search(_ query: ScriptureSearchQuery, books: Set<Int>? = nil) -> [Hit] {
        var matched: Set<Int>? = nil
        if query.mode == .exactPhrase && !query.strongs {
            var all = ""
            for component in query.components { all += (all.isEmpty ? "" : " ") + component }
            matched = phrase(ScriptureSearchText.words(all))
        } else {
            for component in query.components {
                let found = self.component(component, strongs: query.strongs, prefix: query.prefix)
                if let so = matched {
                    matched = query.mode == .anyWord ? so.union(found) : so.intersection(found)
                } else {
                    matched = found
                }
            }
        }
        var hits: [Hit] = []
        for ordinal in (matched ?? []).sorted() {
            let v = verses[ordinal]
            if let books = books, !books.contains(v.book) { continue }
            hits.append(Hit(book: v.book, chapter: v.chapter, verse: v.verse, lastVerse: v.lastVerse))
        }
        return hits
    }

    /// The verses one component matches: a Strong's number (in a Strong's search; else, or failing that, as words), a word, or the
    /// words of a phrase in order.
    private func component(_ component: String, strongs: Bool, prefix: Bool) -> Set<Int> {
        var found = Set<Int>()
        if strongs, let key = ScriptureSearchQuery.strongsKey(component) {
            if key.hasPrefix("H") || key.hasPrefix("G") {
                found = Set(list("#" + key))
            } else {
                // a bare number: either language
                found = Set(list("#H" + key)).union(list("#G" + key))
            }
        }
        let words = ScriptureSearchText.words(component)
        if words.count == 1 {
            found = found.union(word(words[0], prefix: prefix && !strongs))
        } else if words.count > 1 {
            found = found.union(phrase(words))
        }
        return found
    }

    /// The verses with this word; with `prefix`, with any word that begins with it. A word the Bible does not have whole is looked
    /// for inside its words, for languages written without spaces between words (Thai, Lao, Khmer, Burmese, …) and for a part of a
    /// word typed.
    private func word(_ word: String, prefix: Bool) -> Set<Int> {
        if !prefix, postings[word] != nil { return Set(list(word)) }
        var found = Set<Int>()
        for term in postings.keys where !term.hasPrefix("#") {
            if prefix ? term.hasPrefix(word) : term.contains(word) { found = found.union(list(term)) }
        }
        return found
    }

    /// The verses with these words one after another.
    private func phrase(_ words: [String]) -> Set<Int> {
        guard let firstWord = words.first else { return [] }
        if words.count == 1 { return word(firstWord, prefix: false) }
        var candidates = Set(list(firstWord))
        var w = 1
        while w < words.count { candidates = candidates.intersection(list(words[w])); w += 1 }
        var needle = " "
        for word in words { needle += word + " " }
        var found = Set<Int>()
        for ordinal in candidates where verses[ordinal].words.contains(needle) { found.insert(ordinal) }
        return found
    }

    /// The ordinals of a term's verses, read from its list each time (cheap; and nothing changes once the index is read, so any thread
    /// may search).
    private func list(_ term: String) -> [Int] {
        guard let text = postings[term] else { return [] }
        return Self.decode(text)
    }
}
