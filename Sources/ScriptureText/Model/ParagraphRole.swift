// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

/// What a paragraph *is*, named after USFM 3's paragraph markers (USFM 3.0.11; plan D36), so each platform's styler can be a
/// table and any source format can map onto one vocabulary. Ordinary prose paragraphs (`\p`) have no role (no span). A numbered
/// marker's role always carries its number (`\s` is `s1`). The raw values are the USFM marker names and are stable for storage
/// (encoded text, JSON, a saved style sheet).
public enum ParagraphRole: String, Equatable, Sendable, Codable, CaseIterable {
    // Titles and headings
    /// Book title, levels 1 to 4 (OSIS `<title type="main">` is `mt1`).
    case mt1
    case mt2
    case mt3
    case mt4
    /// A book title at the book's end, levels 1 and 2.
    case mte1
    case mte2
    /// Chapter label (`<title type="chapter">`).
    case cl
    /// Chapter description.
    case cd
    /// Major section heading, levels 1 to 3 (a title in a `majorSection` div is `ms1`).
    case ms1
    case ms2
    case ms3
    /// Major section reference range (`<title type="scope">`).
    case mr
    /// Section heading, levels 1 to 4 (a title in a `subSection` div is `s2`).
    case s1
    case s2
    case s3
    case s4
    /// Section reference range.
    case sr
    /// Parallel passage references (`<title type="parallel">`).
    case r
    /// Descriptive title, e.g. a Psalm superscription (`<title type="psalm">`). Canonical text.
    case d
    /// Speaker identification (`<speaker>`).
    case sp
    /// Acrostic heading, e.g. the Hebrew letters in Psalm 119.
    case qa

    // Paragraphs (an ordinary paragraph, `\p`, has no role)
    /// A paragraph with no first-line indent: text going on after poetry or a quotation.
    case m
    /// An indented paragraph, levels 1 to 3.
    case pi1
    case pi2
    case pi3
    /// An indented paragraph with no first-line indent.
    case mi
    /// A centred paragraph (an inscription).
    case pc
    /// A right-aligned paragraph (a refrain).
    case pr
    /// A letter's opening.
    case po
    /// A letter's closing.
    case cls
    /// Embedded text: its opening, a paragraph, its closing, a refrain.
    case pmo
    case pm
    case pmc
    case pmr
    /// A paragraph with a hanging indent, levels 1 to 3.
    case ph1
    case ph2
    case ph3
    /// A liturgical note.
    case lit

    // Poetry
    /// Poetry lines by indent level (`<l level="1…4">`).
    case q1
    case q2
    case q3
    case q4
    /// A centred poetry line.
    case qc
    /// A right-aligned poetic aside: Selah (`<l type="selah">`).
    case qr
    /// Embedded poetry, levels 1 to 3.
    case qm1
    case qm2
    case qm3
    /// A Hebrew note at a psalm's end.
    case qd

    // Lists
    /// List items by nesting depth, 1 to 4 (`<item>`).
    case li1
    case li2
    case li3
    case li4
    /// Items of a list in embedded text, levels 1 to 4.
    case lim1
    case lim2
    case lim3
    case lim4
    /// A list's header.
    case lh
    /// A list's footer.
    case lf

    // Introductions
    /// An introduction's major title, levels 1 to 4.
    case imt1
    case imt2
    case imt3
    case imt4
    /// An introduction's ending title, levels 1 and 2.
    case imte1
    case imte2
    /// An introduction's section heading, levels 1 and 2.
    case is1
    case is2
    /// An introduction outline's title.
    case iot
    /// Outline entries by level, 1 to 4 (`<div type="outline">` is `io1`).
    case io1
    case io2
    case io3
    case io4
    /// Introduction paragraph (`<div type="introduction">`).
    case ip
    /// An indented introduction paragraph.
    case ipi
    /// An introduction paragraph with no first-line indent.
    case im
    /// An indented introduction paragraph with no first-line indent.
    case imi
    /// A quotation in an introduction.
    case ipq
    /// A quotation in an introduction, with no first-line indent.
    case imq
    /// A right-aligned introduction paragraph (a quotation's reference).
    case ipr
    /// Poetry in an introduction, levels 1 to 3.
    case iq1
    case iq2
    case iq3
    /// A list in an introduction, levels 1 and 2.
    case ili1
    case ili2
    /// Explanatory or bridge text in an introduction.
    case iex

    /// Bible text, as opposed to editorial additions. Only canonical text has
    /// word anchors and can be highlighted or selected for copying (D35, D38).
    public var isCanonical: Bool {
        switch self {
        case .d, .m, .pi1, .pi2, .pi3, .mi, .pc, .pr, .po, .cls, .pmo, .pm, .pmc, .pmr, .ph1, .ph2, .ph3, .lit, .q1, .q2, .q3,
             .q4, .qc, .qr, .qm1, .qm2, .qm3, .qd, .li1, .li2, .li3, .li4, .lim1, .lim2, .lim3, .lim4, .lh, .lf: return true
        case .mt1, .mt2, .mt3, .mt4, .mte1, .mte2, .cl, .cd, .ms1, .ms2, .ms3, .mr, .s1, .s2, .s3, .s4, .sr, .r, .sp, .qa,
             .imt1, .imt2, .imt3, .imt4, .imte1, .imte2, .is1, .is2, .iot, .io1, .io2, .io3, .io4, .ip, .ipi, .im, .imi, .ipq,
             .imq, .ipr, .iq1, .iq2, .iq3, .ili1, .ili2, .iex: return false
        }
    }

    /// A title-like role: set apart from the text around it, and never the
    /// place for a verse-number marker.
    public var isHeading: Bool {
        switch self {
        case .mt1, .mt2, .mt3, .mt4, .mte1, .mte2, .cl, .cd, .ms1, .ms2, .ms3, .mr, .s1, .s2, .s3, .s4, .sr, .r, .d, .sp, .qa,
             .imt1, .imt2, .imt3, .imt4, .imte1, .imte2, .is1, .is2, .iot: return true
        case .m, .pi1, .pi2, .pi3, .mi, .pc, .pr, .po, .cls, .pmo, .pm, .pmc, .pmr, .ph1, .ph2, .ph3, .lit, .q1, .q2, .q3, .q4,
             .qc, .qr, .qm1, .qm2, .qm3, .qd, .li1, .li2, .li3, .li4, .lim1, .lim2, .lim3, .lim4, .lh, .lf, .io1, .io2, .io3,
             .io4, .ip, .ipi, .im, .imi, .ipq, .imq, .ipr, .iq1, .iq2, .iq3, .ili1, .ili2, .iex: return false
        }
    }

    /// The role a name stands for: a role's raw value, or one of the names roles had before 0.5.0 (`mt`, `ms`, `io`, now
    /// numbered); nil for a name that is not a role.
    public static func named(_ name: String) -> ParagraphRole? {
        switch name {
        case "mt": return ParagraphRole.mt1
        case "ms": return ParagraphRole.ms1
        case "io": return ParagraphRole.io1
        default: return ParagraphRole(rawValue: name)
        }
    }

    /// The poetry role for an OSIS `level` (missing or out of range clamps).
    public static func poetry(level: Int) -> ParagraphRole {
        switch level {
        case ...1: return .q1
        case 2: return .q2
        case 3: return .q3
        default: return .q4
        }
    }

    /// The list-item role for a nesting depth (1 = outermost list; deeper clamps).
    public static func listItem(depth: Int) -> ParagraphRole {
        switch depth {
        case ...1: return .li1
        case 2: return .li2
        case 3: return .li3
        default: return .li4
        }
    }
}
