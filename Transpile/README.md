# Transpile

The Kotlin parity tests of the package at the repository root. That package is a [Skip](https://skip.dev) package: its library
targets are transpiled to Kotlin for Android when it is built (plan D158). This package holds only tests, so that the package above stays
free of Skip's test machinery; it depends on it by path (`..`), and a user of that package never sees this one (SwiftPM resolves only the
package at the repository root).

## What runs

`swift test` runs each test target twice: as Swift on macOS, and, through Skip's test harness, as Kotlin on a JVM Android runtime (needs
Gradle, a JDK 21 or later (Robolectric needs it for Android SDK 36) and the Android SDK, as for any Skip project). Both must pass.

- `ScriptureTextTests` (0.4.0): encoded text read into the model. The fixtures in `Resources/` were made by the host's library
  (eBiblia's `encoded_fixtures` example) from public-domain text and our own: the KJV's Psalm 119 three ways (with headings; with
  Strong's and morphology markers; a verse a line with cross references), the Fourfold Gospel's Matthew 1 (a GBF commentary with notes),
  John 3 from eBible.org's KJV 2006 in USFM with every option on, and an invented chapter with one of everything. Psalm 119, decoded, is
  compared with the digests 0.3.3's own parser wrote (`expected_default.txt`, `expected_markers.txt`, `expected_lines.txt`, unchanged);
  every fixture's model, every field of every span, verse, word and note, with `expected_decoded.txt`, which the Swift run wrote. Also
  bytes that are not encoded text (a later version, cut short anywhere) throw, a verse is found, painted and copied alone, a tap finds
  what a full read of the spans would, and the time a decode takes (printed: about 2 ms for Psalm 119 with every marker, in both).
- Another provider (0.4.1), in the same target: every fixture keeps the rules `validationProblems()` checks; every fixture written as
  JSON reads back as the same model, every field; `provider_example.json`, written by hand as a provider that knows nothing of encoded
  text would (unknown keys, a span of an unknown kind, a character outside the Basic Multilingual Plane), reads as the model built in
  code; and a text that breaks each rule gets the same list of problems in Swift and Kotlin.

Until 0.3.3 the targets here were the parsers' (`ScriptureTextOSISTests`, `ScriptureTextSourceTests`, `ScriptureTextSearchTests`):
they found two Android bugs the Swift tests could not (a repeated entry shown twice, and `ScriptureText`'s `contains(verse:)` holding
every verse up to its own). The parsers are the library's now, checked against 0.3.3 there.

To rewrite the expected file after a deliberate change of the fixtures: `GENERATE_EXPECTED=1 swift test --filter testGenerate` (the
Swift run is the reference; the Kotlin run must then match it).

## The viewer's check on Android

`Checks/WrapperCheck.kt` shows a chapter through the package's SwiftUI `ScriptureViewer` on Android (the `ScriptureViewerSkipUI`
module, whose body is the Compose viewer), checks the text on screen, and that a controller command reaches the view. It ran on the emulator (2026-11-17). It is not
wired into `swift test` (it needs an emulator and test dependencies the generated project does not have): to run it, build the package at
the repository root, add the file to
`../.build/plugins/outputs/scriptureviewer/ScriptureViewerSkipUI/destination/skipstone/ScriptureViewerSkipUI/src/androidTest/kotlin/scripture/viewer/skip/ui/`, add
`androidx.compose.ui:ui-test-junit4`, `androidx.test.espresso:espresso-core:3.7.0` and `ui-test-manifest` to that module's
`build.gradle.kts`, and run `gradle :ScriptureViewerSkipUI:connectedDebugAndroidTest` in its `skipstone` folder.

## Writing code the transpiler takes

Every library target of the package at the root is transpiled, so all of its code must follow these.

**What it accepts** (plan D158): `Int` only (no `UInt8`/`UInt32`/`Unicode.Scalar`); text as code point arrays through `CodePoints`; no
`Substring` or `String.Index`; no double optionals, no mutated tuples, no tuples in arrays (two arrays side by side, or a small struct);
`Codable` synthesised only for structs and enums with raw values: write any other by hand, in the type's body, with a keyed container
(the model's JSON does: `ScriptureText`, `Span`, `Note`, the lexical values), and an enum with associated values under `#if !SKIP`; `public` (not `package`) where a type crosses modules. Where Swift infers a type through a closure or a generic
(`.span(.link(target: $0))`, `list.append(.init(…))`), write the type out (`Frame.Kind.span(ScriptureText.Attribute.link(target: $0))`).
Write the NUL character as `"\u{0000}"`: Skip writes `"\u{0}"` as `"\u0"`, which Kotlin rejects. Write a character outside the Basic
Multilingual Plane itself, not as an escape: Skip writes `"\u{1D50A}"` as `"\u1D50A"`, which Kotlin reads as U+1D50 and an "A".

**What it accepts but gets wrong.** These compile and run, and give a different answer in Kotlin; the parity tests are what find them:
- Inside a function whose argument label is also a property's name (`contains(verse number:)`), write `self.verse` for the property: in
  Kotlin the parameter takes the label's name and hides it.
- Do not build a string from a sequence operation on a string (`String(text.drop { … })`, `prefix(while:)`): in Kotlin these give a list of
  characters, not a string. Walk the code points (`CodePoints.of`, `CodePoints.string`).
- Do not test text with `Character` properties (`isWhitespace`, `isPunctuation`, `isNumber`) or Foundation's `CharacterSet`: a Kotlin
  `Char` is one UTF-16 unit, and the platforms' sets differ (Skip's `CharacterSet.whitespaces` is a short fixed list). Use the classes in
  `CodePoints` (`isWhiteSpace`, `isHorizontalWhiteSpace`, `isPunctuation`, `isSymbol`, `isNumber`, `isDecimalDigit`), which give the
  same answer on both platforms.
- No regular expressions: write the match out (`GBFParser.separatedReferences` is one, with the expression it replaces in its comment).

**What it rejects that Swift takes**, found on the way: `contains` on an array of strings inside a condition (use a `switch`), a
ternary that assigns an optional (use an `if`), an empty array literal with no type to go by (`XCTAssertEqual(list, [])`; name a typed
constant), a decoded array used straight from `decodeIfPresent(…) ?? []` (decode into a typed local first), and `replacingOccurrences` in a file without `import Foundation` (Skip's Foundation
supplies it).

**What is slow in Kotlin** (measured: these made the parser ten times slower before they were fixed; Psalm 119 went from about 105 ms to
about 10–12 ms warm on the emulator): do not grow a string with `+=` in a loop (a Kotlin string is copied each time: use `TextBuffer`); do
not `append` to an array that is a stored property in a loop (each append copies the array: use a local array, or `GrowingList`); and do
not keep a struct that is changed often as another type's stored property (each read of the property copies it: make it a class if it has
one owner). (`TextBuffer` and `GrowingList`, which the parsers used for this, left with them in 0.4.0.) `Android/demo` has a `DecodeBenchmark` to measure with.

When the Kotlin run fails to compile, the log names the Kotlin line; the Swift line is in the same message.
