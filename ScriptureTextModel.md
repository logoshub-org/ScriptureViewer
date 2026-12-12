# The scripture text model

`ScriptureText` (`Sources/ScriptureText/Model/ScriptureText.swift`) is what a provider makes of a module's markup (built in code,
read from JSON, or read from encoded text: "Providing text" below) and what both viewers draw: a
chapter of a Bible or commentary, a dictionary entry, a devotional day. This file explains its shape, the rules it keeps, why it is
built this way, and what could still change. The viewer's inputs and events are in [ScriptureViewerContract.md](ScriptureViewerContract.md).

## The shape: one string and labelled ranges

```mermaid
flowchart LR
    subgraph Sources["Source markup"]
        OSIS[OSIS]
        ThML[ThML]
        GBF[GBF]
        TEI[TEI]
        USFM[USFM]
        Plain[Plain text]
    end
    Library["A provider<br/>parses and presents<br/>(eBiblia is the reference;<br/>the package's own parsers until 0.3.3)"]
    Encoded["Encoded text, JSON,<br/>or built in code"]
    subgraph Model["ScriptureText"]
        direction TB
        Text["text<br/>one String, the whole chapter"]
        Spans["spans<br/>start · length · attribute<br/>in start order"]
        Verses["verses<br/>verse · start · length"]
        Words["words<br/>verse · index · start · length"]
        Notes["notes<br/>id · text · references"]
        Identity["identity<br/>work · book · chapter"]
    end
    subgraph Uses["What reads it"]
        IOS["iOS styler<br/>→ NSAttributedString"]
        Android["Android styler<br/>→ Spannable"]
        Taps["tapTarget(atUTF16Offset:)"]
        Highlights["highlights, copy, search"]
    end
    Sources --> Library --> Encoded --> Model
    Model --> IOS
    Model --> Android
    Model --> Taps
    Model --> Highlights
```

A short example: the start of Psalm 119 in the KJV, with Strong's markers shown (the offsets are illustrative).

```
text:   ¹Blessed<H835> are the undefiled in the way …
        0123456789…

spans:  start  length  attribute
        0      1       verseNumber(1)
        1      7       word(lemma: "strong:H835", morph: nil)
        8      6       strongs("strong:H835")        ← the visible <H835> marker
        …

verses: verse 1, start 0, length 95 …
words:  (verse 1, index 0, start 1, length 7) …
notes:  (none in this verse)
```

- **`text`** is plain: no markup, no styling. Paragraphs are separated by `\n`.
- **`spans`** label ranges of `text` with what they *are*: a verse number, red letter, small text, bold, italic, a Strong's or
  morphology marker, a word with its lemma, a footnote marker, a link, a block with a paragraph role (heading, poetry line), the
  divine name, superscript, a ruby base with its gloss.
- **`verses`** say where each verse (or bridge, `1-2`, or part, `14a`) lies in `text`.
- **`words`** anchor every word of canonical text to *(verse, index)*.
- **`notes`** hold footnote and cross-reference bodies; only their marker is in `text`.
- **`identity`** names the chapter, when the host gave it.

## The rules it keeps

1. **Offsets are UTF-16 code units.** This is the unit `NSString` and Kotlin's `String` index by, so an offset means the same
   character on both platforms. A character outside the Basic Multilingual Plane is two units, and nothing splits the pair.
2. **Spans carry meaning, never looks.** A span says *red letter* or *divine name*, never a colour or a font. Each platform's styler and
   theme decide how it looks, so night mode, fonts and accessibility sizes do not touch the model.
3. **Saved data keys on words, not offsets.** Turning on Strong's markers or a verse per line adds text and moves every offset after
   it. A highlight, a note or a selection is stored as *(verse, word index)*, which does not move.
4. **Notes live outside the text.** Copying and search do not meet footnote bodies; the marker in `text` points at the note by id.
5. **Everything is in start order.** `spans` are ordered by start, the longer first where two start together (an outer span before the
   spans inside it), and otherwise in the order they were given. `verses` and `words` are ordered by start; neither overlaps.
   The model keeps the spans in order itself: the initialiser orders them, and so does every assignment to `spans`, including
   `spans.append(…)`. The initialiser orders `verses` and `words`; code that changes them afterwards keeps the order (the model's own
   helpers, such as `prependingHeading`, do). `ScriptureText.isOrdered(_:)` checks a list of spans.

Rule 5 matters because some sources do not give spans in order. The ThML and TEI parsers record a span when its element closes, so an
outer span comes after the spans inside it; hosts that build a text by hand append as they go. Ordering is a single pass when the
spans are already in order, which is what the builder produces.

## Finding things by position

A tap gives the viewer a UTF-16 offset, and the model answers what is there: `tapTarget(atUTF16Offset:)`, with the verse and word
around it.

**Verses and words** never overlap and are in start order, so a binary search finds the one item that can hold the offset:
the last one starting at or before it. That is about 12 steps for a chapter of a few thousand words, instead of reading them all.

**Spans** can overlap: a link over several words, a marker inside a word, red letter over a whole verse. A binary search finds where
to start, but a span that starts much earlier can still cover the offset. So the model keeps one more list beside the spans, the
**tap reach**: for each span, the furthest end reached by any span a tap can land on (markers, links, verse numbers, words) among it
and the spans before it.

```mermaid
flowchart LR
    A["Binary search:<br/>last span starting<br/>at or before the offset"] --> B{"tap reach here<br/>past the offset?"}
    B -- yes --> C["Read this span:<br/>covers the offset?<br/>keep the best"]
    C --> D["step back one span"] --> B
    B -- no --> E["Stop: no earlier span<br/>can cover the offset"]
```

The search walks back only while some earlier tappable span could still reach the offset, so long spans that are not tappable
(red letter, blocks, headings) never hold it up. Among the spans found, the most specific wins (a marker over a link, a link over a
verse number, a verse number over a word), then the shortest, then the first in order: the same choice as reading every span.

The tap reach is derived from the spans and kept with them; it is not encoded when the model is saved as JSON, and is rebuilt when it
is read back.

The same search serves two other readers of the spans:

- **Copying a range** (`copiedText`) leaves out footnote, Strong's and morphology markers and sets verse numbers apart. All of these
  are tappable kinds, so it searches for the last span starting before the range's end and walks back while the tap reach says a span
  could still reach into the range. It reads only the spans that touch the range, not the whole chapter.
- **Painting a verse highlight** (`resolve`) starts the highlight after the verse's number marker. The marker starts where the verse
  does, so a binary search finds it directly, instead of a scan of every span for every highlight.

## Why this shape

**It is the shape both platforms' text already has.** `NSAttributedString` on iOS and `Spannable` on Android are both "one string
and a list of styled ranges". Each styler turns the model into its platform's text in one pass over the spans, with no tree to walk.
Rich-text editors and readers commonly store text the same way, as plain text with marks over ranges.

**It crosses a language boundary cheaply.** The model packs into a few plain blocks: the text, the spans as columns of integers
(start, length, kind, a value or an index into a table), a table of strings (link targets, note ids and texts), the lexical values,
and the verses and words as integer arrays. Since 0.4.0 the core that parses sits in another language than the viewer (the host's
library, in Rust), and the model crosses that boundary in exactly this form, once per chapter: "Encoded text" below.

## What could change

**Structured lexical data** (0.3.0). Set out in full in the next section.

**Markers outside the text: built differently, as parsing once (0.3.0).** The objection to markers outside the text was drawing
them as inline decorations, which neither platform's text view takes well. 0.3.0 keeps markers in the text the viewer draws, but
parses a chapter once with every marker (and everything else an option can show) written in, and makes the text for a set of
options from that, in one pass. See "Parsed once, presented per option" below.

**Not planned: spans as parallel arrays.** Storing starts, lengths and attributes in separate arrays pays off with hundreds of
thousands of spans; a chapter has a few thousand.

## Parsed once, presented per option (0.3.0)

Since 0.4.0 this is the host's library's work, not the package's: the library (eBiblia's `ebtext`, a port of the parsers below,
checked against 0.3.3 on every chapter and entry of a local corpus) parses once and presents for the reader's options, and the encoded
text carries the result. The description stays here because it says what the text the viewer is given is.

Until 0.3.0 each parser took the reader's options and wrote only what they showed, so a change of option parsed the chapter
again, and a parsed chapter was one per set of options. From 0.3.0 a parser writes everything any option can show and says which
option shows which part; `present` makes the text for one set of options (PocketSword's D264 step 2, D269).

**What a parse gives: `ParsedText`.**
- `full`: a `ScriptureText` with every heading, footnote and cross-reference marker (with the word joiners that tie it to its word),
  Strong's and morphology marker, red letter, and every accent and point; verses run on.
- `gates`: the stretches of `full` that an option shows, each with its `GateKind` (heading, Strong's marker, morphology marker,
  footnote marker, cross-reference marker). Three kinds work the other way round, a line end shown only when headings, footnotes or
  cross-references are hidden, where one of them takes the blank line beside it when shown.
- `verseBreaks`: where a verse starts after a space; "verse per line" puts a line end there.

**What `present(Presentation)` does,** in one pass over the text: cuts the gated parts that are off; settles the spaces and line
ends at each cut as a parse with that option off would have written them (a space after a line end or a verse number goes, a
space before a cut gives way to the one after it, line-end runs either side of a cut line keep the larger, a word joiner left after
a space goes); starts a span or verse whose start was cut at its first content after the cut; leaves a verse that was cut whole
empty at the end of the text before it; ends a word's range at a marker shown inside it; drops red letter when off; takes out
accents and points (`TextTransforms`, one scalar at a time); and maps every offset.

**The parsers' options** keep only what the module decides: OSIS variants, verse numbers and quotation marks (`OSISqToTick`), USFM
verse numbers, plain text's line breaks, a ThML or TEI module's name. A commentary that always shows a verse per line (GBF's) has
its verse breaks written as line ends at parse.

**How it was checked.** Before the options moved, every chapter and entry of the local corpus (OSIS, USFM, GBF, ThML, TEI), each under
twelve sets of options, was presented and compared with the parse with those options: 806,724 comparisons, none differing. The
parse with options was then removed; its results are kept as hashes beside the local corpus, which the corpus tests now check
against, and the committed golden files and Kotlin digests were left as they were and still match.

**For a store of parsed chapters** (PocketSword's D264 step 3), a `ParsedText` is the thing to keep: it is the same whatever the
reader chooses.

## Providing text (0.4.1)

The viewer shows a `ScriptureText` and does not know who made it. Anything that can say what a chapter's text is, where its verses
and words lie and what its ranges mean can feed it: a library over SWORD modules or USFM files, a server's API, a database, test data
written by hand. eBiblia (SWORD modules and USFM Bibles, in Rust) is the reference provider, the first and the one the fixtures come
from; nothing in the package depends on it, and the package's tests check every rule below against what it makes.

### Three ways in

| Route | Suits | Platforms |
|---|---|---|
| Built in code: `ScriptureText(text:spans:verses:notes:words:identity:)` | A provider in Swift (or Kotlin, through Skip) with data of its own | iOS, Android |
| JSON: `ScriptureText(json:)` | A provider in any language, a server, a text written by hand; the simplest to write | iOS, Android (0.4.1) |
| Encoded text: `ScriptureText(encoded:)` | A library in another language, crossing once per chapter; the smallest and quickest to read | iOS, Android |

All three make the same model, and `json()` writes any model as JSON. A provider does not have to put spans, verses or words in
order: the model sorts them when it is made.

### The rules a provider keeps

`validationProblems()` checks these, and lists what breaks them, one line each (empty when the text keeps them all). It is for a
provider's tests and debug builds; the viewer does not call it, and draws a text that breaks a rule as well as it can.

1. **Ranges are UTF-16.** Every start and length counts UTF-16 code units, lies inside `text`, and never falls between the two units of
   a character outside the Basic Multilingual Plane.
2. **A block covers whole lines.** A `block` span starts at the start of the text or after a `\n`, and ends at the end of the text or
   before a `\n`. An ordinary prose paragraph has no span: `\n` alone separates it.
3. **Verses do not overlap.** A verse's range starts at its verse-number marker, where it has one (a text shown without verse numbers
   has none), and runs to the next verse's start, trailing whitespace left out. A bridge (`1-2`) is one range, `verse` its first verse
   and `lastVerse` its last, after it. A verse in parts (`14a`, `14b`) is a range for each part, with `label` the part's number.
4. **Words are counted in each verse.** Every word of canonical text has an anchor: its verse, and its `index` counting 0, 1, 2 … in
   text order within the verse (through every part of a verse in parts). The anchor's range is the word without the punctuation
   around it, inside a range of its verse; anchors do not overlap.
5. **Notes are named once.** Each note's `id` is used once, and each `footnote` span names a note.

These the check cannot see, and the viewer relies on them:

- **Spans say what text is, never how it looks**: red letter, not red; a heading, not a font size. Each platform's theme decides.
- **A word keeps its index whatever the reader shows.** Saved highlights, notes and selections key on *(verse, word index)*, so a
  provider numbers the same words the same way with Strong's markers, headings or notes shown or hidden, and from one version of
  itself to the next. Two providers of the same Bible need not agree: saved data is keyed by the work (`PassageIdentity.work`).
- **Only canonical text has words.** Headings and other roles that are not canonical (`ParagraphRole.isCanonical`) carry no anchors,
  and markers (Strong's, morphology, footnote) are text of their own, outside the word they follow.
- **A chapter names itself.** `identity` (the work, its versification, the OSIS book id and the chapter) is what turns a word anchor
  into a `WordReference` that outlasts the text on show; a text with no identity can be shown but not saved against.

### JSON

The model as a JSON object. Only `text` is required; every list may be left out, keys a reader does not know are ignored, and a span
of a kind it does not know is left out (its text shows plain), so a newer provider still feeds an older viewer. A known kind without
its value, or a value of the wrong type, throws the decoder's error. `Transpile/Tests/ScriptureTextTests/Resources/provider_example.json`
is a whole example, read the same in Swift and in Kotlin.

```json
{
  "text": "A Psalm of David\n1 In the beginning LORD spoke* 2-3 Let there be light.",
  "spans": [
    {"start": 0, "length": 16, "kind": "block", "role": "s1"},
    {"start": 17, "length": 1, "kind": "verseNumber", "verse": 1},
    {"start": 19, "length": 2, "kind": "word",
     "lexical": {"strongs": [{"language": "hebrew", "number": 7225}], "morphology": [{"scheme": "oshm", "code": "HR/Ncfsa"}]}},
    {"start": 36, "length": 4, "kind": "divineName"},
    {"start": 46, "length": 1, "kind": "footnote", "id": "n1"},
    {"start": 48, "length": 3, "kind": "verseNumber", "verse": 2}
  ],
  "verses": [{"verse": 1, "start": 17, "length": 30}, {"verse": 2, "lastVerse": 3, "start": 48, "length": 23}],
  "words": [{"verse": 1, "index": 0, "start": 19, "length": 2}, {"verse": 1, "index": 1, "start": 22, "length": 3}],
  "notes": [{"id": "n1", "text": "Or, said."}],
  "identity": {"work": "EXAMPLE", "versification": "KJV", "book": "Ps", "chapter": 1}
}
```

(The words are cut short here: a whole text anchors every word of verse 1 and verse 2.)

| Span `kind` | Its value | |
|---|---|---|
| `block` | `role` | A `ParagraphRole` by its USFM name (below). A role this reader does not know gives no span: the text shows as an ordinary paragraph. `mt`, `ms` and `io`, the names before 0.5.0, read as `mt1`, `ms1` and `io1`. |
| `verseNumber` | `verse` | The verse number the marker shows. |
| `redLetter`, `small`, `bold`, `italic`, `divineName`, `superscript` | none | |
| `ruby` | `gloss` | The gloss set over the span's text, its base. |
| `strongs` | `number` | A visible Strong's marker's number: `{"language": "greek" or "hebrew", "number": 7225, "suffix": "a"}`; `language` and `suffix` may be left out. |
| `morph` | `code` | A visible morphology marker's code: `{"scheme": "robinson", "code": "N-NSF", "language": "He"}`. The scheme by name: `robinson`, `oshm`, `packard`, `strongMorph`, `unfoldingWord`, or any other name; `""` or left out for none. `language` may be left out. |
| `word` | `lexical` | What the word carries: `{"strongs": [...], "morphology": [...], "unrecognised": ["lemma.TR:και"]}`, each list may be left out, and `lexical` too. |
| `footnote` | `id` | The note's `id`. |
| `link` | `target` | Where it goes, an OSIS reference such as `John.3.16`. |

| Object | Keys |
|---|---|
| verse | `verse`, `start`, `length`; `lastVerse` for a bridge, `label` for a number printed otherwise (`3a`, a published number) |
| word | `verse`, `index`, `start`, `length` |
| note | `id`, `text`; `references` (OSIS references, none if left out), `kind` (`footnote`, the default, or `crossReference`) |
| identity | `work`, `versification`, `book` (an OSIS id), `chapter` (left out for content that is not a chapter) |

**Paragraph roles (0.5.0).** A role is named after the USFM 3 marker that makes it, with its number where USFM numbers it, and an
ordinary paragraph (`\p`) has none. Titles and headings: `mt1`–`mt4`, `mte1`, `mte2`, `cl`, `cd`, `ms1`–`ms3`, `mr`, `s1`–`s4`, `sr`,
`r`, `d`, `sp`, `qa`. Paragraphs: `m`, `pi1`–`pi3`, `mi`, `pc`, `pr`, `po`, `cls`, `pmo`, `pm`, `pmc`, `pmr`, `ph1`–`ph3`, `lit`.
Poetry: `q1`–`q4`, `qc`, `qr`, `qm1`–`qm3`, `qd`. Lists: `li1`–`li4`, `lim1`–`lim4`, `lh`, `lf`. Introductions: `imt1`–`imt4`,
`imte1`, `imte2`, `is1`, `is2`, `iot`, `io1`–`io4`, `ip`, `ipi`, `im`, `imi`, `ipq`, `imq`, `ipr`, `iq1`–`iq3`, `ili1`, `ili2`, `iex`.
The headings, titles and introductions are not canonical (`ParagraphRole.isCanonical`); `d`, a psalm's title, is. The classic style
sheet gives each its look, from USFM 3's own style sheet (USFM 3.0.11, `usfm_sb.sty`): centred, right-aligned, indented by its level,
hanging, italic. A sheet saved before 0.5.0 still loads: its `mt`, `ms` and `io` are `mt1`, `ms1` and `io1`, and the sheet's
`superscript` (raised text's look, in the text's own colour) and `rubyScale` (a gloss's size, half its base's) take their defaults.

**Superscript and ruby (0.5.0).** Superscript is drawn raised and smaller, in the colour of the text around it. A ruby gloss is drawn
centred over its base, in the base's colour, at `rubyScale` of its size; the lines of a paragraph with ruby are set further apart, and
its first line lower, to make room for it. The base's own look is unchanged, so a reader that knows no ruby shows the base alone.

Before 0.4.1 the model's JSON was Swift's synthesised form, on iOS only; JSON written by 0.4.0 does not read in 0.4.1 (nothing saved
it). Encoded text is smaller and quicker to read than JSON; JSON is easier to write and to read by eye.

## Encoded text (0.4.0)

From 0.4.0 the package parses nothing. A provider parses a module's markup (eBiblia: OSIS, GBF, ThML, TEI, plain text, USFM),
presents it for the reader's options, and hands the host the result as bytes; the host passes the bytes to
`ScriptureText(encoded:)`, which reads them into the model field for field. The package and the provider do not depend on each other:
this layout is the contract between them. Version 2 (0.5.0; version 1 was 0.4's, and is not read), little-endian, every section at a multiple of 8 bytes from the start, read in
place (on Android the decoder reads the Kotlin byte array the host has, with no copy). `EBTX`, the format's tag, is only its name:
any provider may write it.

| Part | Contents |
|---|---|
| Header (16 bytes) | `EBTX`; the version (u16, 2); flags (u16, 0); the number of sections (u32); 0 (u32). Then per section: its id, its offset from the start and its length in bytes (three u32). |
| TEXT (1) | The text, UTF-16LE: the unit every offset counts. |
| SPANS (2) | The count, then four columns of that many: start, length, value (u32 each), kind (u16). |
| VERSES (3) | The count, then per verse five u32: verse, start, length, the last verse of a bridge (0 for none), the label (a string, or NONE). |
| NOTES (4) | The count, then per note five u32: id and text (strings), kind (0 footnote, 1 cross reference), its references (first and count in REFS). |
| WORDS (5) | The count, then per word four u32: verse, index, start, length. |
| STRINGS (6) | The count, count + 1 byte offsets into the blob, the UTF-8 blob. Each distinct string once; a string is named by its index. |
| LEX (7) | Four counts (numbers, codes, data, list). Strong's numbers, three u32 each (language: 0 none, 1 Greek, 2 Hebrew; the number; the suffix, a string or NONE). Morphology codes, four u32 each (scheme: 0 another, by its name, 1 Robinson, 2 OSHM, 3 Packard, 4 Strong's tense numbers, 5 unfoldingWord; that other scheme's name or NONE; the code; the language or NONE). A word's data, six u32 each (first and count in the list of its numbers, its codes and its unrecognised tokens). The list. |
| REFS (8) | The count, then string indexes: the notes' references. |
| IDENTITY (9) | When the text has one: work, versification, book (strings), chapter (NONE for none). |

NONE is 0xFFFFFFFF. Span kinds and their values: 1 block (the role's USFM name, a string: see JSON's roles above), 2 verse number (the
verse), 3 red letter, 4 small, 5 bold, 6 italic, 7 Strong's marker (a number of LEX), 8 morphology marker (a code of LEX), 9 word (a
datum of LEX), 10 footnote (its id), 11 link (its target), 12 divine name, 13 superscript, 14 ruby (its gloss, a string). A role is
stored by name so that a provider can add one without the readers moving in step.

**What a reader does with what it does not know.** It skips a section whose id it does not know, and reads a section it needs and does
not find as empty. It leaves out a span of a kind it does not know, so its text shows plain, and a block of a role it does not know,
so its text shows as an ordinary paragraph. It refuses any other version, bytes that do
not start `EBTX`, and any count, offset or index that points outside the bytes (`EncodedTextError`): it never reads past the end.

**How it is checked.** The Kotlin parity tests decode the library's Psalm 119 (three sets of options) and compare it with the digests
0.3.3's own parser wrote, unchanged; and every fixture's model, every field, in Swift and in Kotlin. The iOS styler's golden file, made
from 0.3.3's parse of the invented chapter, is unchanged against the library's. In the library, every chapter and entry of the local
corpus and of its USFM Bibles, encoded by the library and decoded here, was checked equal to 0.3.3's parse and
presentation, last for 0.5.0 with the new detail mapped back; the library's reading was then accepted in place of
0.3.3's (eBiblia's `docs/ARCHITECTURE.md` §8). This decoder is checked against that reading over the whole corpus by
eBiblia's `crates/ebtext/tools/parity_decoder.sh`. The 0.5.0 fixture `usfm_roles` (an invented USFM chapter) holds USFM 3's roles, superscript and ruby. Decoding Psalm 119 with every marker takes about 2 ms (the Mac, and Kotlin on the JVM); on the Android
emulator, 25 ms the first time in a process and 2 to 3 ms after.

## Typed Strong's numbers and morphology (0.3.0)

Built in 0.3.0 as set out here (PocketSword's D229, D268). Before it, a word's lexical data travelled as text:
`word(lemma: "strong:H0853 strong:H07225", morph: "robinson:N-NSF")`, and the visible markers as `strongs("strong:H07225")` and
`morph("robinson:N-NSF")`. Every reader took that text apart again: the tap resolver (`TapLinks.strongs`, `TapLinks.morph`), the
Strong's search (`strongsKey` in `Highlight.swift`; gone in 0.6.0, when the marks became the host's), the iOS styler, and in PocketSword the study lookups. Each knew the format a
little differently, and each parsed it on every use.

### Where the typing happens

Where the data is first understood, which is the parsers, not where the bytes are read. SwordKit hands over each verse's raw markup,
and the numbers are attributes inside it that only a markup parser sees; USFM Bibles never pass through SwordKit at all. Every
parser already hands a word's lexical data to one function, the shared builder's `emitWordMarkers(lemma:morph:)`, so the text is
parsed into typed values there, once, at parse time. The types live in ScriptureText, the one layer every source reaches.

```mermaid
flowchart LR
    SW["SWORD module"] --> SK["SwordKit<br/>raw markup, untyped"]
    SK --> P1["OSIS · ThML · GBF parsers<br/>read lemma= morph=,<br/>&lt;sync&gt;, &lt;WH…&gt;"]
    U["eBible USFM file"] --> P2["USFM parser<br/>reads strong= x-morph="]
    P1 --> B["ScriptureTextBuilder<br/>emitWordMarkers<br/>parses once"]
    P2 --> B
    B --> M["ScriptureText<br/>typed spans"]
    M --> V["viewers, taps, highlights,<br/>copy, search"]
    M --> H["PocketSword study layer"]
    H --> AD["one SWORD adapter<br/>typed value → module key,<br/>search query"]
    AD --> SK2["SwordKit<br/>plain strings"]
```

SwordKit stays as it is: it takes and returns plain strings, and does not depend on ScriptureText. The way back to SWORD (a
dictionary module's key for a number, which differs by module, such as `07225` or `7225`; SWORD's search query for a lemma; which
modules define Greek or Hebrew numbers) becomes one adapter in PocketSword's study layer, instead of knowledge spread over the app.

### The types

```swift
/// A Strong's number: G3056, H07225, H1234a.
public struct StrongsNumber: Hashable, Sendable {
    public enum Language: Sendable { case greek, hebrew }
    public var language: Language?     // nil when the source gives bare digits (some ThML)
    public var number: Int             // 7225: leading zeros are not part of the number
    public var suffix: String?         // the letter some lexicons add ("a" in H1234a)
    public var display: String         // "H7225", for showing; formats for SWORD belong to the adapter
}

/// A morphology code and the scheme it belongs to.
public struct MorphologyCode: Hashable, Sendable {
    public enum Scheme: Sendable { case robinson, oshm, packard, strongsMorph, unfoldingWord, other(String) }
    public var scheme: Scheme          // "robinson:" → .robinson; GBF's <WTG5719> → .strongsMorph; USFM's x-morph="He,Ncmsa" → .unfoldingWord
    public var code: String            // "N-NSF", "HVqp3ms", "5719", "Ncmsa"
    public var language: String?       // where the code names it: "He" in "He,Ncmsa"
}

/// What a word carries: zero or more of each, and whatever the parser did not recognise, kept as it came.
public struct LexicalData: Hashable, Sendable {
    public var strongs: [StrongsNumber]
    public var morphology: [MorphologyCode]
    public var unrecognised: [String]  // other lemma schemes ("lemma.TR:…"): nothing in today's text is dropped
}
```

The attributes change with them:

| Before 0.3.0 | 0.3.0 |
|---|---|
| `.word(lemma: String?, morph: String?)` | `.word(LexicalData)` |
| `.strongs(String)`, the visible `<H7225>` marker | `.strongs(StrongsNumber)` |
| `.morph(String)`, the visible `(N-NSF)` marker | `.morph(MorphologyCode)` |

Each source maps onto them as follows:

| Source | Text before 0.3.0 | Typed |
|---|---|---|
| OSIS `<w lemma="strong:H07225" morph="robinson:N-NSF">` | `strong:H07225`, `robinson:N-NSF` | `H 7225`, `robinson N-NSF` |
| OSIS with two lemmas, `lemma="strong:H0853 strong:H07225"` | one string with a space | two `StrongsNumber`s |
| GBF `<WH0430>`, `<WTG5719>` | `strong:H0430`, `strongMorph:TG5719` (as OSIS writes Strong's tense numbers) | `H 430`, `strongsMorph 5719` |
| ThML `<sync type="Strongs" value="G3056"/>` | `strong:G3056` | `G 3056` |
| USFM `\w word\|strong="H7225" x-morph="He,Ncmsa"\w*` | `strong:H7225`, `He,Ncmsa` (no scheme) | `H 7225`, `unfoldingWord Ncmsa`, language `He` |

### What it changes, and what it gives

- **One definition of the format.** Parsing lives in one place, the builder; every reader gets values. The tap resolver's, the
  search's and PocketSword's own parsing go.
- **The API says what it holds.** A tap on a Strong's number gives a `StrongsNumber`, not a string and a `"language"` entry in a
  dictionary of attributes. `TapTarget` gains typed fields for it.
- **Faster where it repeats.** "Find all occurrences" compares numbers instead of splitting and parsing every word's lemma on every
  search; comparing two `StrongsNumber`s is comparing two integers and a letter.
- **The duplicate goes.** With Strong's markers shown, a word and the marker after it each carry the number. The marker can carry the
  same typed value, and code that pairs them can compare values instead of strings.
- **Mislabels show.** Before 0.2.6 the GBF parser stored `<WT…>` tense numbers as `robinson:` codes with their letter dropped
  (`robinson:5719`), so a Robinson lookup misread them; a string label can be wrong silently, while a typed scheme is chosen in one
  place and tested there.
- **Leading zeros stop mattering.** `H07225` and `H7225` are the same number. `strongsKey` stripped the zeros by hand; the type
  holds an integer.

### What it costs

- **An API change**, so a minor version: 0.3.0. PocketSword's eight places that match `.strongs` or `.word(lemma:)` change in the
  same step, and the SWORD adapter is added there.
- **Every parser's call into the builder**, and the builder's parsing, written once.
- **The golden files on both platforms**, whose digests print the attributes. They are regenerated by Swift, and Kotlin must match,
  as for any model change.
- **JSON written by an earlier version does not decode.** Nothing saved the model before 0.3.0 (PocketSword does not), so no
  fallback is kept: the attributes' JSON is what Swift synthesises.

It is best done with the D199 work on the fixtures (PocketSword's plan), or when the study features next grow.

## Tests

- `Tests/ScriptureTextTests/SpanOrderTests.swift`: spans given out of order, ties, assignment and append, verses and words out of
  order, a JSON round trip, overlapping spans found from every offset, every range copied and every verse highlighted as a read of
  every span would.
- `Transpile/Tests/ScriptureTextOSISTests`: Psalm 119 with Strong's and morphology markers, as Swift and as Kotlin: the parsed spans
  are in order, and at every seventh offset the tap target, its verse and its word are what reading every span gives.
