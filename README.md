# ScriptureViewer

A native scripture reader view for SwiftUI apps on iOS and Compose apps on Android. Each platform has its own viewer, TextKit 2 on iOS and a Kotlin `TextView` under Compose on Android, over one text model, [eBiblia](https://github.com/logoshub-org/eBiblia)'s `EbScriptureText`, and one set of inputs and events, written in Swift for iOS and in Kotlin for Android.

Give it a chapter of scripture and it shows it as styled, scrollable, selectable text, then tells your app what the reader taps, selects and scrolls to. Your app keeps control of everything else: screens, navigation, bookmarks, lookups and settings.

## Where the scripture comes from

eBiblia, PocketSword's library for SWORD modules and USFM Bibles, parses a chapter, presents it for the reader's options and gives it as an `EbScriptureText`: the text the viewer shows. The text's rules (what a tap lands on, what a copy gives, where a highlight paints) and the style sheet are eBiblia's too. Another provider's text comes in through eBiblia's JSON form, `EbScriptureText(json:)` on iOS and `EbScriptureText.fromJson` on Android.

## How the text is shaped

An `EbScriptureText` is plain text with no markup in it, and a separate list of ranges that say what parts of it are. There are no tags, backslashes or escapes in the text; this approach is usually called standoff markup.

```
text:   "1 In the beginning God created the heaven and the earth."
spans:  0–1   verse number 1
        2–4   word "In", Strong's H7225
verses: verse 1 is 0–56
words:  (verse 1, word 0) is 2–4, (verse 1, word 1) is 5–8, …
```

The only characters in `text` besides the words are ones the reader sees on screen, such as the verse number `1`, a footnote `*` or a visible `<H7225>`. Offsets count UTF-16 units, the same on iOS and Android. Saved bookmarks and notes key on *(verse, word number)*, not on offsets, so they stay put when the reader shows or hides markers. The model is described in eBiblia's [API](https://github.com/logoshub-org/eBiblia/blob/main/docs/API.md#the-text-ebscripturetext).

## What the viewer gives your app

- Scrolls to an exact verse and reports which verse is at the top
- Headings, poetry, footnotes, cross-references, red letter, Strong's numbers, right-to-left text
- Selection and copy across paragraphs, with a reference line on copied text
- Bookmark and search highlights, and focus on a single verse. The viewer does no searching: your app gives what a search found as ranges of the text (`searchMarks`), and the viewer paints them
- Events for taps on a verse number, word, note or link, and for scrolls, swipes, selections and menu items
- Night mode, or a white, sepia or grey page by day; fonts, sizes and insets set by your app
- An optional quiet underline on words that carry a Strong's number or morphology code, to show they can be tapped

## Installing

**iOS** (iOS 17 or later). In Xcode, choose **File > Add Package Dependencies**, enter the URL below, and add the **ScriptureViewer** library. eBiblia comes with it.

```swift
.package(url: "https://github.com/logoshub-org/ScriptureViewer.git", exact: "0.7.0")
```

**Android** (Android 9, API 28, or later). Each release carries the library as a Maven folder, `ScriptureViewer-android-<version>-maven.zip` with its SHA-256: add the folder as a Maven repository beside eBiblia's, and depend on `org.logoshub:scriptureviewer:<version>`, which brings `org.logoshub:ebiblia`. See [Android/README.md](Android/README.md).

## Quick look

```swift
import ScriptureViewer                               // eBiblia's types come with it

guard let chapter = library.text(forModule: "KJV", book: "Gen", chapter: 1, options: options) else { return }   // an EbScriptureText

ScriptureViewer(text: chapter)                      // shows it, with the default theme and settings

// Most apps also listen and steer:
let controller = ScriptureViewerController()
var events = ScriptureViewerEvents()
events.onTap = { target in print(target.kind, target.key) }   // an EbTapTarget: a verse number, word, note or link
ScriptureViewer(text: chapter, controller: controller, events: events)
controller.scroll(toVerse: 16)
```

```kotlin
ScriptureViewer(text = chapter, controller = controller, events = events)   // scripture.viewer.compose.ScriptureViewer
```

Every parameter but `text` is optional: `theme` (night mode, page colour, font, size, style sheet), `highlights` (bookmarks, search marks),
`configuration` (insets, scrolling, the selection menu), `controller` and `events`.

## Learn more

- [Instructions.md](Instructions.md) covers installing, the viewer's inputs and events, Android, the tests and versions.
- [ScriptureViewerContract.md](ScriptureViewerContract.md) specifies the viewer's inputs and events one by one.
- [Android/README.md](Android/README.md) covers the Android library: building it, its tests, and how it differs from the iOS view.

## Licence

Apache-2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
