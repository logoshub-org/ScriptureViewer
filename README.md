# ScriptureViewer

A native scripture reader view for SwiftUI apps on iOS, and Compose UI on Android (tanspiled by [Skip](https://skip.dev).

Give it a chapter of scripture and it shows it as styled, scrollable, selectable text, then tells your app what the reader taps, selects and scrolls to. Your app keeps control of everything else: screens, navigation, bookmarks, lookups and settings.

## Where the scripture comes from

You supply the text, already parsed. From 0.4.0 ScriptureViewer parses no module markup: a library (PocketSword's is eBiblia, which
reads SWORD modules and USFM Bibles) parses a chapter, presents it for the reader's options, and hands your app **encoded text**, a
compact binary form of the text model. The app passes the bytes to `ScriptureText(encoded:)`. The layout is set out in
[ScriptureTextModel.md](ScriptureTextModel.md#encoded-text-040). (Until 0.3.3 the package had its own parsers for OSIS, GBF, ThML, TEI,
plain text and USFM; they moved into the library, so one parser serves the reader and the search.)

## What the viewer gives your app

- Scrolls to an exact verse and reports which verse is at the top
- Headings, poetry, footnotes, cross-references, red letter, Strong's numbers, right-to-left text
- Selection and copy across paragraphs, with a reference line on copied text
- Bookmark and search highlights, and focus on a single verse
- Events for taps on a verse number, word, note or link, and for scrolls, swipes, selections and menu items
- Night mode, fonts, sizes and insets set by your app

## Installing

In Xcode, choose **File > Add Package Dependencies**, enter the URL below, and add the **ScriptureViewer** library.

```swift
.package(url: "https://github.com/logoshub-org/ScriptureViewer.git", exact: "0.4.0")
```

Requires iOS 17. The text model is also available as a separate library (`ScriptureText`) with no UI framework.

## Quick look

```swift
import ScriptureViewer

let chapter = try ScriptureText(encoded: bytes)   // the bytes your library made of John 3

ScriptureViewer(text: chapter, theme: theme, highlights: marks,
                configuration: setup, controller: controller, events: events)
```

## Learn more

- [Instructions.md](Instructions.md) covers the libraries, getting encoded text into the viewer, the viewer's inputs and events, the Skip
  build and Android, and the tests.
- [ScriptureViewerContract.md](ScriptureViewerContract.md) specifies the viewer's inputs and events one by one.
- [ScriptureTextModel.md](ScriptureTextModel.md) explains the text model: its shape, the rules it keeps (UTF-16 offsets, spans in start order), how a tap finds what is under it, encoded text, and what could change.

## Licence

MPL-2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
