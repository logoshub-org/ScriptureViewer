// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// A USFM Bible's search index (`ScriptureSearchIndex`): built from every chapter of every book, parsed as the reader parses them with
// the words alone (no headings, notes or cross-references, whose words are not the verses'), and kept in the Bible's own folder, so it
// goes when the Bible is removed or replaced.

import Foundation
import ScriptureText
import ScriptureTextUSFM

public enum USFMSearch {

    /// The index's file in a Bible's folder, named for its format, so that whether a Bible has a current index is a look at its folder
    /// and an index in another format is built again (and the old file taken away).
    public static let fileName = "search-index-v" + String(ScriptureSearchIndex.formatVersion) + ".txt"

    /// Where the Bible's index is kept.
    public static func indexURL(for bible: USFMBible) -> URL {
        bible.folder.appendingPathComponent(fileName)
    }

    /// The Bible's index, read from its folder; nil when it has none yet (or one in an older format).
    public static func storedIndex(for bible: USFMBible) -> ScriptureSearchIndex? {
        ScriptureSearchIndex.read(from: indexURL(for: bible))
    }

    /// Whether the Bible has an index in the current format (a look for its file; the file is not read).
    public static func hasIndex(_ bible: USFMBible) -> Bool {
        FileManager.default.fileExists(atPath: indexURL(for: bible).path)
    }

    /// Builds the Bible's index and keeps it in its folder (a few seconds for a whole Bible: every chapter is parsed). `progress` hears
    /// the share done, 0 to 1, after each book.
    @discardableResult
    public static func buildIndex(for bible: USFMBible, progress: ((Double) -> Void)? = nil) -> ScriptureSearchIndex {
        let builder = ScriptureSearchIndex.Builder()
        // The words of the text alone: no headings, notes or markers (a Strong's number is found by its word's data).
        var plain = Presentation()
        plain.headings = false
        plain.footnotes = false
        plain.crossReferences = false
        // the books in the versification's order, which is reading order
        var files: [IndexedBook] = []
        for file in bible.books {
            if let index = bible.versification.bookIndex(named: file.osisID) { files.append(IndexedBook(index: index, file: file)) }
        }
        files.sort { $0.index < $1.index }
        var done = 0
        for entry in files {
            for chapter in entry.file.chapters {
                if let parsed = bible.chapter(book: entry.file.osisID, chapter: chapter) {
                    builder.add(book: entry.index, chapter: chapter, text: parsed.present(plain))
                }
            }
            done += 1
            progress?(Double(done) / Double(max(files.count, 1)))
        }
        let index = builder.build()
        try? index.write(to: indexURL(for: bible))
        // an index in an older format goes
        if let files = try? FileManager.default.contentsOfDirectory(at: bible.folder, includingPropertiesForKeys: nil) {
            for file in files where file.lastPathComponent.hasPrefix("search-index") && file.lastPathComponent != fileName {
                try? FileManager.default.removeItem(at: file)
            }
        }
        return index
    }

    private struct IndexedBook {
        var index: Int
        var file: USFMBible.BookFile
    }

    /// The Bible's index: the one kept in its folder, else one built now (and kept).
    public static func index(for bible: USFMBible, progress: ((Double) -> Void)? = nil) -> ScriptureSearchIndex {
        storedIndex(for: bible) ?? buildIndex(for: bible, progress: progress)
    }

    /// A hit as the apps write a reference: "John 3:16", or "John 3:16-17" for a bridge, with the versification's book name.
    public static func reference(_ hit: ScriptureSearchIndex.Hit, in bible: USFMBible) -> String {
        let books = bible.versification.books
        let name = hit.book >= 0 && hit.book < books.count ? books[hit.book].name : ""
        var text = name + " " + String(hit.chapter) + ":" + String(hit.verse)
        if let last = hit.lastVerse { text += "-" + String(last) }
        return text
    }

    /// The books a search may look in: all (nil), a testament's, or one book's (by name, as the versification has it).
    public static func books(in bible: USFMBible, testament: Versification.Testament? = nil, book: String? = nil) -> Set<Int>? {
        if let book = book {
            guard let index = bible.versification.bookIndex(named: book) else { return Set<Int>() }
            return Set([index])
        }
        guard let testament = testament else { return nil }
        var found = Set<Int>()
        var index = 0
        for b in bible.versification.books {
            if b.testament == testament { found.insert(index) }
            index += 1
        }
        return found
    }
}
