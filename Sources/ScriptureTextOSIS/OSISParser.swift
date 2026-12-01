// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import ScriptureText
import ScriptureTextMarkup

/// Parses raw OSIS verse entries — as SWORD stores them — into a
/// `ScriptureText` (plan D32). Pure Swift, no dependencies, no platform code.
///
/// The parse never throws: the tokenizer is tolerant by design, and a
/// malformed module degrades to its text rather than failing.
public struct OSISParser: Sendable {

    /// One module entry. Verse 0 is the chapter or book introduction.
    public struct VerseEntry: Sendable, Equatable {
        public var verse: Int
        public var osis: String

        public init(verse: Int, osis: String) {
            self.verse = verse
            self.osis = osis
        }
    }

    /// The module's settings (plan D269): what its conf and its markup decide, not the reader. The reader's options (headings,
    /// notes, Strong's and morphology markers, red letter, verse per line, accents and points) are applied by
    /// `ParsedText.present`.
    public struct Options: Sendable, Equatable {
        public enum Variants: Sendable, Equatable {
            case primary, secondary, all
        }

        /// Which reading to keep where a module offers variants (LXX). Primary is what the app has always shown.
        public var variants: Variants = .primary
        /// Show the verse number at the start of each verse.
        public var verseNumbers = true
        /// Supply quotation marks for `<q>` elements that carry no `marker`
        /// attribute: `"` at odd levels, `'` at even ones. This is the module's
        /// `OSISqToTick` setting, which SWORD treats as on unless the conf says
        /// `false`; an explicit `marker` (even an empty one) always wins.
        public var quoteMarks = true

        public init() {}
    }

    public var options: Options
    public var profile: ScriptureContentProfile

    public init(options: Options = Options(), profile: ScriptureContentProfile = .chapter) {
        self.options = options
        self.profile = profile
    }

    /// Parses one chapter (or one entry) as a **single stream**: the element
    /// stack carries across entries, because OSIS containers span verses. The
    /// result holds everything a reader's option can show; `present` it for a
    /// reader's options (plan D269).
    ///
    /// `identity` says which chapter this is (the host knows; the parser does
    /// not) and is carried on the result for word references (D41).
    public func parse(_ entries: [VerseEntry], identity: PassageIdentity? = nil) -> ParsedText {
        var builder = OSISBuilder(options: options)
        for entry in entries {
            if profile.buildsVerseRanges { builder.beginVerse(entry.verse) }
            MarkupTokenizer.tokenize(entry.osis, into: &builder)
        }
        var result = builder.finish()
        result.full.identity = identity
        return result
    }

    /// Parses a single OSIS fragment (a dictionary entry, an "about" page).
    public func parse(osis: String) -> ParsedText {
        var builder = OSISBuilder(options: options)
        MarkupTokenizer.tokenize(osis, into: &builder)
        return builder.finish()
    }
}
