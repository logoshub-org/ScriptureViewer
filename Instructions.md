# ScriptureViewer instructions

The details behind the [README](README.md): the products, how to feed the viewer text, Android, tests and versions. The
viewer's full boundary, input by input and event by event, is in [ScriptureViewerContract.md](ScriptureViewerContract.md).

## Contents

- [What the package does and does not do](#what-the-package-does-and-does-not-do)
- [Products](#products)
- [Installing](#installing)
- [Getting text into the viewer](#getting-text-into-the-viewer)
- [Showing it](#showing-it)
- [Android](#android)
- [Tests](#tests)
- [Versions](#versions)
- [Licence](#licence)

## What the package does and does not do

The app that embeds it does the co-ordinating: it finds the scripture, decides what to show and what a tap should do. ScriptureViewer
turns a loaded text into a styled, scrollable, selectable text and reports what the reader does with it. It opens no screens, reads no
preferences, resolves no lookups and searches for nothing (a search's marks are ranges the app gives). Its one dependency is eBiblia,
for the text model.

## Products

| Product | What it is | Needs |
|---|---|---|
| `ScriptureViewer` (Swift) | The viewer and its contract: a SwiftUI view over a TextKit 2 text view, and the values, events and controller a host talks to it through. `import ScriptureViewer` gives eBiblia's types too. | iOS 17, eBiblia |
| `org.logoshub:scriptureviewer` (Android) | The same viewer as a composable over a `TextView`, and the same contract in Kotlin (package `scripture.viewer`). | Android 9 (API 28), eBiblia's Android library |

On macOS `ScriptureViewer` is a placeholder that shows nothing, so code shared with iOS still builds on a Mac; the contract is there in
full.

Until 0.6.0 the package had its own text model (`ScriptureText`, a product of its own) and Skip transpiled it and the contract to
Kotlin. From 0.7.0 the model, its rules and the style sheet are eBiblia's (`EbScriptureText`, `EbStyleSheet`), the same on both
platforms, and the Android contract is written in Kotlin. Until 0.3.3 the package also parsed module markup; from 0.4.0 that was a
provider's work, and it is eBiblia's.

## Installing

**iOS.** In Xcode: File, Add Package Dependencies, enter `https://github.com/logoshub-org/ScriptureViewer`, choose a version, and add
the **ScriptureViewer** library. In a `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/logoshub-org/ScriptureViewer.git", exact: "0.8.0"),
],
targets: [
    .target(name: "MyApp", dependencies: [
        .product(name: "ScriptureViewer", package: "ScriptureViewer"),
    ]),
]
```

The package takes eBiblia's (`https://github.com/logoshub-org/eBiblia`) up to its next minor version; an app that uses eBiblia itself
names a version in that range.

**Android.** Each release carries `ScriptureViewer-android-<version>-maven.zip` (and its SHA-256), a Maven folder holding
`org.logoshub:scriptureviewer`. Unzip it, with eBiblia's `eBiblia-android-<version>-maven.zip`, into folders the app's Gradle
settings name as Maven repositories, and depend on `org.logoshub:scriptureviewer:<version>`; its POM brings the eBiblia it was built on.
`Android/tools/fetch-ebiblia.sh` shows the fetch, with its checksum.

## Getting text into the viewer

The viewer shows an `EbScriptureText`, eBiblia's text model. eBiblia parses a chapter or entry, presents it for the reader's options
(headings, notes, red letter, Strong's numbers and morphology, verse per line, accents and points), and gives it ready to show:

```swift
import ScriptureViewer

let chapter = library.text(forModule: "KJV", book: "John", chapter: 3, options: options)   // EbScriptureText?
let other = try EbScriptureText(json: data)       // another provider's text, in eBiblia's JSON form
```

On Android, `library.text(name, book, chapter, options)` and `EbScriptureText.fromJson(json)` the same way. The model, its JSON and
its rules are set out in eBiblia's [API](https://github.com/logoshub-org/eBiblia/blob/main/docs/API.md#the-text-ebscripturetext);
`validationProblems()` checks a text against them, for a provider's tests. A change of option is a new call to eBiblia, and a new text.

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

## Android

One `ScriptureViewer`, two realisations behind the same contract. On iOS it is a SwiftUI view over the UIKit text view. On Android it is
a composable over a `TextView`, `scripture.viewer.compose.ScriptureViewer`, which the app's Compose screens call; the contract's types
are `scripture.viewer`'s, the Kotlin of `Sources/ScriptureViewer/ScriptureViewerContract.swift` and `ScriptureBarScrollRule.swift`,
with the same names, values and rules (values are data classes with `List`s and `IntRange`s, and the controller's state is Compose
state). A change to the contract changes both, with their tests. The Android library, how it is built and tested, and how it differs
from the iOS view are in [Android/README.md](Android/README.md).

## Tests

The tests read eBiblia's text JSON (`Tests/ScriptureViewerTests/Fixtures`): chapters eBiblia made from the public-domain texts in
[TestModules/](TestModules/README.md) and from our own invented chapter. The text's rules are tested in eBiblia; here, the viewers and the
contract.

- **Mac:** `swift test`, the quickest while working: the contract (the controller, the bar rule) and the package's guards. The iOS
  viewer's tests are empty here (UIKit).
- **iOS simulator:** `xcodebuild test -scheme ScriptureViewer -destination 'platform=iOS Simulator,name=…'`. This also runs
  `ScriptureViewerTests`, the iOS viewer in a window: scrolling to a verse, the verse at the top, a resize, a theme change, the end,
  gestures, the selection menu, and the styler against its golden file.
- **Android:** the contract's tests on the JVM (`./gradlew :scriptureviewer:testDebugUnitTest`), the same cases as the Swift's, and the
  viewer's instrumented tests on an emulator (see [Android/README.md](Android/README.md)).

CI runs the iOS tests, the Android build with the contract's tests, and the instrumented tests on an emulator.

## Versions

Semantic versioning. While the version starts with 0, the public API may still change between minor versions. The public surface of the
viewer target is kept small on purpose: what a host needs is `public`, and a test (`PackageGuardTests`) fails if it grows unnoticed.

## Licence

The package is MPL-2.0 (see [LICENSE](LICENSE)): each source file states it. An application under any licence, open-source or
proprietary, may use it; changes to the package's own files are shared under MPL-2.0. It may be combined into a GPL application
(MPL-2.0 sections 1.12 and 3.3): never attach MPL-2.0's Exhibit B. The test modules keep their own licences: see [NOTICE](NOTICE).
