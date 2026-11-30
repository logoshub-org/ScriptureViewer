// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import ScriptureTextSearch
import ScriptureText
import ScriptureTextUSFM
import ScriptureTextVersification

/// A USFM Bible's search index (plan D95): built from the KJV 2006 excerpts (Genesis, Psalms, John, with Strong's numbers), searched by
/// words, phrases, prefixes and Strong's numbers, within a range, and kept in the Bible's folder.
struct ScriptureSearchTests {

    static let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("TestModules/USFM/eng-kjv2006")

    /// The Bible copied to a folder of its own, so the index is not written into the repository.
    static func bible() throws -> USFMBible {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("search-\(UUID().uuidString)/eng-kjv2006")
        try FileManager.default.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: source, to: folder)
        return try USFMBible(folder: folder)
    }

    static let shared: (bible: USFMBible, index: ScriptureSearchIndex) = {
        let bible = try! ScriptureSearchTests.bible()
        return (bible, USFMSearch.buildIndex(for: bible))
    }()

    private func references(_ query: ScriptureSearchQuery, books: Set<Int>? = nil) -> [String] {
        let (bible, index) = Self.shared
        return index.search(query, books: books).map { USFMSearch.reference($0, in: bible) }
    }

    @Test func theIndexHoldsEveryVerseOfTheBooks() {
        let (_, index) = Self.shared
        // Genesis 1533, Psalms 2461, John 879 verses in the KJV (a few bridges or parts aside)
        #expect(index.verses.count > 4800 && index.verses.count < 4900, "\(index.verses.count)")
        #expect(index.termCount > 5000)
    }

    @Test func allTheWordsFindTheVersesWithEveryOne() {
        let found = references(.typed("loved world begotten"))
        #expect(found.contains("John 3:16"))
        #expect(found.allSatisfy { $0.hasPrefix("John") })
        #expect(references(.typed("GOD SO LOVED")).contains("John 3:16"), "whatever the case")
    }

    @Test func anyWordFindsTheVersesWithOne() {
        let any = references(.typed("perish everlasting", mode: .anyWord))
        let both = references(.typed("perish everlasting"))
        #expect(any.count > both.count)
        #expect(both.contains("John 3:16"))
    }

    @Test func aPhraseIsItsWordsInOrder() {
        #expect(references(.typed("only begotten son", mode: .exactPhrase)).contains("John 3:16"))
        #expect(!references(.typed("son begotten only", mode: .exactPhrase)).contains("John 3:16"), "not in another order")
        // a quoted phrase among words
        let quoted = references(.typed("\"in the beginning\" God"))
        #expect(quoted.contains("Genesis 1:1"))
        #expect(quoted.contains("John 1:1"))
    }

    @Test func aPrefixFindsTheWordsThatBeginWithIt() {
        // a part of a word the Bible does not have whole is looked for inside its words
        #expect(references(.typed("begott")).contains("John 3:16"))
        // a whole word is not: "light" does not find "lights" (Genesis 1:16 has only "lights" and "light")
        #expect(references(.typed("lights")).contains("Genesis 1:16"))
        let prefixed = references(.typed("begott", prefix: true))
        #expect(prefixed.contains("John 3:16"))
        #expect(prefixed.contains("John 1:14"))
    }

    @Test func aStrongsNumberFindsTheVersesWithAWordThatCarriesIt() {
        let god = references(.typed("H430", strongs: true))
        #expect(god.contains("Genesis 1:1"), "H0430 in the text, H430 asked")
        #expect(god.allSatisfy { !$0.hasPrefix("John") }, "Hebrew only")
        #expect(references(.typed("H0430", strongs: true)) == god)
        let love = references(.typed("G25", strongs: true))
        #expect(love.contains("John 3:16"))
        // a bare number: either language
        let bare = references(.typed("430", strongs: true))
        #expect(Set(god).isSubset(of: Set(bare)))
    }

    @Test func aRangeKeepsTheBooksAsked() {
        let (bible, _) = Self.shared
        let everywhere = references(.typed("light"))
        let john = references(.typed("light"), books: USFMSearch.books(in: bible, book: "John"))
        let old = references(.typed("light"), books: USFMSearch.books(in: bible, testament: .old))
        #expect(!john.isEmpty && john.allSatisfy { $0.hasPrefix("John") })
        #expect(!old.isEmpty && old.allSatisfy { !$0.hasPrefix("John") })
        #expect(john.count + old.count == everywhere.count)
    }

    @Test func theIndexIsKeptInTheBiblesFolderAndReadAgain() throws {
        let (bible, index) = Self.shared
        let stored = try #require(USFMSearch.storedIndex(for: bible))
        #expect(stored.verses == index.verses)
        let query = ScriptureSearchQuery.typed("light darkness")
        #expect(stored.search(query) == index.search(query))
        // another format is not read
        let other = FileManager.default.temporaryDirectory.appendingPathComponent("other-\(UUID().uuidString).txt")
        try "ScriptureSearchIndex 0\nverses 0\nterms 0\n".write(to: other, atomically: true, encoding: .utf8)
        #expect(ScriptureSearchIndex.read(from: other) == nil)
    }

    @Test func whatIsTypedIsSplitIntoWordsAndPhrases() {
        #expect(ScriptureSearchQuery.typed("  love  \"the world\" son* ").components == ["love", "the world", "son"])
        #expect(ScriptureSearchQuery.typed("“grace and truth”").components == ["grace and truth"])
    }

    @Test func strongsNumbersAreKeyedWithoutTheirZeros() {
        #expect(ScriptureSearchQuery.strongsKey("strong:H0430") == "H430")
        #expect(ScriptureSearchQuery.strongsKey("h430") == "H430")
        #expect(ScriptureSearchQuery.strongsKey("G0025") == "G25")
        #expect(ScriptureSearchQuery.strongsKey("0430") == "430")
        #expect(ScriptureSearchQuery.strongsKey("H0430a") == "H430")
        #expect(ScriptureSearchQuery.strongsKey("love") == nil)
        #expect(ScriptureSearchQuery.strongsKey("lemma.usfm:λόγος") == nil)
    }

    @Test func wordsAreFoldedAsTheReaderCountsThem() {
        #expect(ScriptureSearchText.words("“Let there be light”: and") == ["let", "there", "be", "light", "and"])
        #expect(ScriptureSearchText.words("神爱世人") == ["神", "爱", "世", "人"], "each ideograph a word")
        #expect(ScriptureSearchText.words("LORD’s") == ["lord’s"])
    }

    /// The apps write numbered books with digits and Revelation without "of John"; the versification's names have Roman numerals
    /// (0.2.14): either finds the book, so a range of one book, a result's verse and the reader's chapter all find it.
    @Test func aBookIsFoundByTheNameTheAppsWrite() {
        guard let v = Versification.paratext("English") else { Issue.record("no English system"); return }
        let first = v.bookIndex(named: "I Corinthians")
        #expect(first != nil)
        #expect(v.bookIndex(named: "1 Corinthians") == first)
        #expect(v.bookIndex(named: "3 John") == v.bookIndex(named: "III John"))
        #expect(v.bookIndex(named: "Revelation") == v.bookIndex(named: "Revelation of John"))
        #expect(v.bookIndex(named: "Revelation") != nil)
        #expect(v.bookIndex(named: "4 John") == nil)
    }

    @Test func theListsRoundTrip() {
        let ordinals = [0, 3, 4, 120, 31000]
        #expect(ScriptureSearchIndex.decode(ScriptureSearchIndex.encode(ordinals)) == ordinals)
        #expect(ScriptureSearchIndex.decode("") == [])
    }
}
