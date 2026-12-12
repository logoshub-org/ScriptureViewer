# ScriptureViewer

A native scripture reader view for SwiftUI apps on iOS and Compose apps on Android. Each platform has its own viewer, TextKit 2 on iOS and a Kotlin `TextView` under Compose on Android; they share one text model and one set of inputs and events, written in Swift and transpiled to Kotlin by [Skip](https://skip.dev).

Give it a chapter of scripture and it shows it as styled, scrollable, selectable text, then tells your app what the reader taps, selects and scrolls to. Your app keeps control of everything else: screens, navigation, bookmarks, lookups and settings.

## Where the scripture comes from

You supply the text, already parsed. ScriptureViewer parses no text markup, and works with any provider of text. A provider parses a Bible chapter, presents it for the reader's options, and gives your app the text model in one of three forms:

- compact bytes, for `ScriptureText(encoded:)`
- JSON, for `ScriptureText(json:)`, on iOS and Android
- values built in code

eBiblia, PocketSword's library for SWORD modules and USFM Bibles, is the reference provider. The forms, the rules a provider keeps and a check for them (`validationProblems()`) are set out in [ScriptureTextModel.md](ScriptureTextModel.md#providing-text-041).

## How the text is shaped

A `ScriptureText` is plain text with no markup in it, and a separate list of ranges that say what parts of it are. There are no tags, backslashes or escapes in the text; this approach is usually called standoff markup. USFM, OSIS and GBF are inputs a provider turns into this form: the viewer never sees them.

```
text:   "1 In the beginning God created the heaven and the earth."
spans:  0–1   verse number 1
        2–4   word "In", Strong's H7225
verses: verse 1 is 0–56
words:  (verse 1, word 0) is 2–4, (verse 1, word 1) is 5–8, …
```

The only characters in `text` besides the words are ones the reader sees on screen, such as the verse number `1`, a footnote `*` or a visible `<H7225>`. They are in the string because they are drawn, laid out and selected like any other text; when the reader hides them, the provider leaves them out. Offsets count UTF-16 units, the same on iOS and Android. Saved bookmarks and notes key on *(verse, word number)*, not on offsets, so they stay put when the reader shows or hides markers.

## What the viewer gives your app

- Scrolls to an exact verse and reports which verse is at the top
- Headings, poetry, footnotes, cross-references, red letter, Strong's numbers, right-to-left text
- Selection and copy across paragraphs, with a reference line on copied text
- Bookmark and search highlights, and focus on a single verse. The viewer does no searching: your app gives what a search found as ranges of the text (`searchMarks`), and the viewer paints them
- Events for taps on a verse number, word, note or link, and for scrolls, swipes, selections and menu items
- Night mode, or a white, sepia or grey page by day; fonts, sizes and insets set by your app
- An optional quiet underline on words that carry a Strong's number or morphology code, to show they can be tapped

## Installing

In Xcode, choose **File > Add Package Dependencies**, enter the URL below, and add the **ScriptureViewer** library.

```swift
.package(url: "https://github.com/logoshub-org/ScriptureViewer.git", exact: "0.6.0")
```

Xcode asks you to trust the Skip build plugin the first time (**Trust & Enable**). Nothing of Skip runs in an iOS app, and an iOS-only
app can leave it out: see [Instructions.md](Instructions.md#skip-and-android).

Requires iOS 17. On Android, the same package serves an app built with [Skip](https://skip.dev) (the `ScriptureViewerSkipUI`
product, Android 9, API 28, or later); see [Instructions.md](Instructions.md#skip-and-android). The text model is also available as a
separate library (`ScriptureText`) with no UI framework.

## Quick look

```swift
import ScriptureViewer

let chapter = try ScriptureText(json: data)        // or ScriptureText(encoded: bytes), from your provider

ScriptureViewer(text: chapter)                      // shows it, with the default theme and settings

// Most apps also listen and steer:
let controller = ScriptureViewerController()
var events = ScriptureViewerEvents()
events.onTap = { target in print(target.kind, target.key) }   // a verse number, word, note or link
ScriptureViewer(text: chapter, controller: controller, events: events)
controller.scroll(toVerse: 16)
```

Every parameter but `text` is optional: `theme` (night mode, page colour, font, size), `highlights` (bookmarks, search marks), `configuration`
(insets, scrolling, the selection menu), `controller` and `events`.

## Learn more

- [Instructions.md](Instructions.md) covers the libraries, getting text into the viewer in any of its three forms, the viewer's inputs and events, the Skip build and Android, and the tests.
- [ScriptureViewerContract.md](ScriptureViewerContract.md) specifies the viewer's inputs and events one by one.
- [ScriptureTextModel.md](ScriptureTextModel.md) explains the text model: its shape, the rules it keeps (UTF-16 offsets, spans in start order), how a tap finds what is under it, how to provide text (built in code, JSON, encoded text), and what could change.

## Licence

Apache-2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
