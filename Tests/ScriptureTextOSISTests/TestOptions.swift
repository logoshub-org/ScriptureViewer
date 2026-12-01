// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import ScriptureText
@testable import ScriptureTextOSIS

/// The parser's options as they were before 0.3.0, for the tests that set them together: the module's settings go to the parser,
/// the reader's to `ParsedText.present` (plan D269). The defaults are the parser's old ones.
struct TestOptions {
    var headings = true
    var redLetter = true
    var footnotes = true
    var crossReferences = true
    var versePerLine = false
    var strongsMarkers = false
    var morphMarkers = false
    var variants: OSISParser.Options.Variants = .primary
    var verseNumbers = true
    var quoteMarks = true
    var greekAccents = true
    var hebrewPoints = true
    var hebrewCantillation = true

    var module: OSISParser.Options {
        var o = OSISParser.Options()
        o.variants = variants
        o.verseNumbers = verseNumbers
        o.quoteMarks = quoteMarks
        return o
    }

    var presentation: Presentation {
        var p = Presentation()
        p.headings = headings
        p.redLetter = redLetter
        p.footnotes = footnotes
        p.crossReferences = crossReferences
        p.versePerLine = versePerLine
        p.strongs = strongsMarkers
        p.morphology = morphMarkers
        p.transforms = TextTransforms(greekAccents: greekAccents, hebrewPoints: hebrewPoints, hebrewCantillation: hebrewCantillation)
        return p
    }

    func parse(_ entries: [OSISParser.VerseEntry], profile: ScriptureContentProfile = .chapter,
               identity: PassageIdentity? = nil) -> ScriptureText {
        OSISParser(options: module, profile: profile).parse(entries, identity: identity).present(presentation)
    }
}
