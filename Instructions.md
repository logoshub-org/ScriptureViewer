# ScriptureViewer instructions

The details behind the [README](README.md): the products, how to feed the viewer text, the Skip build, Android, tests and versions. The
viewer's full boundary, input by input and event by event, is in [ScriptureViewerContract.md](ScriptureViewerContract.md).

## Contents

- [What the package does and does not do](#what-the-package-does-and-does-not-do)
- [Products](#products)
- [Installing](#installing)
- [Getting text into the viewer](#getting-text-into-the-viewer)
- [Showing it](#showing-it)
- [Skip and Android](#skip-and-android)
- [Tests](#tests)
- [Versions](#versions)
- [Licence](#licence)

## What the package does and does not do

The app that embeds it does the co-ordinating: it finds the scripture, decides what to show and what a tap should do. ScriptureViewer
turns a loaded text into a styled, scrollable, selectable text and reports what the reader does with it. It opens no screens, reads no
preferences, resolves no lookups, searches for nothing (a search's marks are ranges the app gives) and has no dependency on any Bible engine.

## Products

| Product | What it is | Needs |
|---|---|---|
| `ScriptureViewer` | The viewer, with the text model. A SwiftUI view over a TextKit 2 text view. | iOS 17 |
| `ScriptureViewerSkipUI` | Android only: the viewer as a SwiftUI view for a Skip app (its body is the Compose viewer). | Skip |
| `ScriptureText` | The text model: text, styled spans, verse ranges, word anchors, paragraph roles, notes, passage identity; read from encoded text or JSON, and checked against its rules. | Foundation |

`ScriptureText` has no UI framework and builds on any platform Swift runs on. On macOS `ScriptureViewer` is a placeholder that shows
nothing, so code shared with iOS and Android still builds on a Mac.

Until 0.3.3 the package also parsed module markup (`ScriptureTextOSIS`, `ScriptureTextGBF`, `ScriptureTextThML`, `ScriptureTextTEI`,
`ScriptureTextPlain`, `ScriptureTextUSFM`, the module source `ScriptureTextSource`, the versifications and the search). From 0.4.0 that
is a provider's work, and the package reads what it makes: [Getting text into the viewer](#getting-text-into-the-viewer).

## Installing

In Xcode: File, Add Package Dependencies, enter `https://github.com/logoshub-org/ScriptureViewer`, choose a version, and add the
**ScriptureViewer** library. Xcode asks you to trust the Skip build plugin the first time (Trust & Enable): see
[Skip and Android](#skip-and-android).

In a `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/logoshub-org/ScriptureViewer.git", exact: "0.6.0"),
],
targets: [
    .target(name: "MyApp", dependencies: [
        .product(name: "ScriptureViewer", package: "ScriptureViewer"),
    ]),
]
```

## Getting text into the viewer

The viewer shows a `ScriptureText`. The package does not parse module markup (0.4.0): a **provider** parses a chapter or entry,
presents it for the reader's options (headings, notes, red letter, Strong's numbers and morphology, verse per line, accents and
points), and hands it over in one of three forms, which all make the same model:

```swift
import ScriptureViewer

let chapter = try ScriptureText(encoded: bytes)   // encoded text: compact bytes, the quickest to read; throws EncodedTextError
let chapter = try ScriptureText(json: data)       // JSON: the simplest to write, from any language (0.4.1)
let chapter = ScriptureText(text: "…", spans: spans, verses: verses, words: words)   // built in code
```

On Android (Kotlin, the transpiled model): `ScriptureText(encoded = Data(platformValue = bytes))` with the provider's `ByteArray`, and
`ScriptureText(json = …)` the same way. The forms, the rules a provider keeps and the JSON are set out in
[ScriptureTextModel.md](ScriptureTextModel.md#providing-text-041); `chapter.validationProblems()` checks a text against the rules, for
a provider's tests.

eBiblia, PocketSword's library, is the reference provider: it makes encoded text from SWORD modules and USFM Bibles
(`EbLibrary.text(forModule:book:chapter:options:)` and its kin), and the package's fixtures come from it. The package and a provider
do not depend on each other; a change of option is a new call to the provider, and a new `ScriptureText`.

`ScriptureDisplayOptions` stays as a value for the reader's choices, for a host to keep and to hand its library.

## Showing it

```swift
ScriptureViewer(text: chapter, theme: theme, highlights: marks, configuration: setup, controller: controller, events: events)
```

| Input | What it is |
|---|---|
| `ScriptureViewerTheme` | Night mode, the page by day (white, sepia or grey), font name and size, wide layout, right to left, an optional style sheet, and `lexicalLinks`: a quiet underline on words that carry a Strong's number or morphology code. |
| `ScriptureHighlights` | Bookmarked verses with their colours, and what a search found, as ranges (`searchMarks`). |
| `ScriptureViewerConfiguration` | Insets, whether it scrolls or sizes to its text, pull to change chapter, extra selection-menu items, or the host's own selection menu in place of the platform's. |
| `ScriptureViewerController` | Your commands (scroll to a verse or offset, focus a verse, clear the selection) and what the reader last did (current verse, offset, selection), observable by your views. |
| `ScriptureViewerEvents` | The closures the viewer calls: `onScroll`, `onTap`, `onGesture`, `onSelectionChange`, `onMenuItem`, `onSelectionMenu`, `onSelectionMenuHide`, `onPull`, `onChromeRequest`, `onShare`, and the one question it asks, `referenceLine`. (`canHideChrome` is kept so that hosts that set it still build; it is no longer asked.) |

The viewer itself scrolls to an exact verse, knows which verse is at the top, dims all but a focused verse, selects and copies across
paragraphs, draws bookmark and search highlights, and finds what a tap landed on (a verse number, a word, a note letter, a link). Each
input and event is specified in [ScriptureViewerContract.md](ScriptureViewerContract.md).

## Skip and Android

It is a [Skip](https://skip.dev) package: when it is built, Skip's build plugin also writes the Kotlin of its library targets, for an
Android app built with Skip. Nothing of Skip runs in an iOS app.

- **Xcode asks you to trust the plugin** the first time (Trust & Enable). Command-line and CI builds pass
  `-skipPackagePluginValidation` to `xcodebuild`.
- **An iOS-only host can leave Skip out**: building with the environment variable `SKIP_ZERO=1` strips the plugin and the Skip
  dependencies, and the package is plain Swift.

One `ScriptureViewer`, two realisations behind the same contract. In an app built with Skip, the same SwiftUI code names the same view:
on iOS it is the UIKit text view; on Android (the `ScriptureViewerSkipUI` product) it is a Compose viewer over a `TextView`, whose
Kotlin is in [Android/](Android/README.md) and is linked into the target. Every library target goes through Skip, and the Kotlin is
checked against the Swift results by the parity tests in [Transpile/](Transpile/). A Skip app built from the package and the viewer's own
instrumented tests run on an Android emulator.

## Tests

The tests read encoded text made by eBiblia from the public-domain texts in [TestModules/](TestModules/README.md) (the KJV, the Fourfold
Gospel, eBible.org's KJV 2006) and from our own invented chapter: `cargo run --release -p ebtext --example encoded_fixtures --
<this repository>` in eBiblia writes them (`Tests/ScriptureViewerTests/Fixtures`, `Transpile/Tests/ScriptureTextTests/Resources`).

- **Mac:** `swift test`, the quickest while working: the model, encoded text, the package's guards. The iOS viewer's tests are empty here (UIKit).
- **iOS simulator:** `xcodebuild test -scheme ScriptureViewer-Package -destination 'platform=iOS Simulator,name=…' -skipPackagePluginValidation`.
  This also runs `ScriptureViewerTests`, the iOS viewer in a window: scrolling to a verse, the verse at the top, a resize, a theme
  change, the end, gestures, the selection menu, and the styler against its golden file (`Tests/ScriptureViewerTests/Fixtures`).
- **Android:** the Kotlin parity tests in [Transpile/](Transpile/) (encoded text read the same in Kotlin as in Swift), and the viewer's instrumented tests on an emulator
  (see [Android/README.md](Android/README.md)).

CI runs the iOS, parity and Android emulator jobs.

## Versions

Semantic versioning. While the version starts with 0, the public API may still change between minor versions. The public surface of the
viewer target is kept small on purpose: what a host needs is `public`, and a test (`PackageGuardTests`) fails if it grows unnoticed.

## Licence

The package is Apache-2.0 (see [LICENSE](LICENSE)): each source file states it. It contains no GPL code, so a proprietary or open-source
application may use it, as the Apache License allows. The test modules keep their own licences: see [NOTICE](NOTICE).
