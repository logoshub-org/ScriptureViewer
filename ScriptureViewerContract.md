# The scripture viewer contract

The viewer is the one part of PocketSword that cannot be written once: it must scroll to an exact verse, know which verse is at the
top, select and copy across paragraphs, and mark words and verses. On iOS that is UIKit (a TextKit 2 `UITextView`); on Android it is a
`TextView` holding a `Spannable`, under a thin Jetpack Compose wrapper (plan D185; Compose's own text, plan D155 and D156, is the
fallback). Everything around it (screens, navigation, lookups, bookmarks,
history, search, downloads) is the host app, written once in Swift and SwiftUI.

This file is the agreed boundary. The code is `Sources/ScriptureText/Viewer/ScriptureViewerContract.swift`: Foundation and
Observation only, no UIKit, so both platforms can implement it. Each platform supplies a `ScriptureViewer` view that takes these
values and reports through these events.

**Names.** One component, one name: `ScriptureViewer`. The package, the SwiftUI view and the contract types (`ScriptureViewerTheme`,
`ScriptureViewerConfiguration`, `ScriptureViewerController`, `ScriptureViewerEvents`, …) all use it. The UIKit class that is called
`ScriptureViewer` today is the old container; it is renamed out of the way when the new view arrives, then removed. `ScriptureTextView`
(the UIKit text view) stays as the iOS implementation underneath.

## The viewer takes

| Input | Type | What it is |
|---|---|---|
| text | `ScriptureText` | The chapter or entry, already parsed and presented by a provider: read from encoded text with `ScriptureText(encoded:)` (0.4.0) or from JSON with `ScriptureText(json:)` (0.4.1), or built in code ([ScriptureTextModel.md](ScriptureTextModel.md#providing-text-041)). |
| theme | `ScriptureViewerTheme` | night mode, font name and size (CSS points), wide layout, right to left, an optional style sheet, and the page by day (`ScriptureViewerPage`: white, sepia or grey, with each page's colours as `#RRGGBB`; night mode ignores it; from 0.2.8 on iOS, from 0.2.10 on Android); and `lexicalLinks`, words with a Strong's number or morphology code drawn as links, a quiet underline in the marker colour (0.3.0, both platforms), drawn by the viewer short of each end of the word so linked words side by side read apart (0.3.1). |
| highlights | `ScriptureHighlights` | bookmark verses with their colours, search terms, a Strong's number. |
| configuration | `ScriptureViewerConfiguration` | top and bottom inset, scrolls or sizes to its text, pull changes chapter, the selection menu's extra items, or `hostSelectionMenu`: the host shows its own menu for a selection in place of the platform's (iOS from 0.2.7, Android from 0.2.11), or `barShowsOnScrollUp` off: scrolling up no longer asks for the host's bars back, which the host brings back in its own way, and `barFollowsPushPastEnd` off: a push past the end of the text neither shows nor hides them (both 0.2.12), or `barTogglesOnPullAtTop`: a pull down at the top toggles them, as the push does (0.2.13). |
| controller | `ScriptureViewerController` | commands the host sends (held until a new text is on show: the host says `willShowNewText()` when it changes the text or the theme, the view says `textWasShown()`, because a view applies state a turn after it is set) (`scroll(toVerse:)`, `scroll(toOffset:)`, `reveal(textOffset:coveredBelow:)`: keeps a spot of the text, a tap's `TapContext.offset`, above the part of the viewer the host is about to cover with a pane, scrolling only as far as that needs and not at all when it already shows, 0.3.1; `focus(verse:)`, `clearFocus()`, `clearSelection()`; and `barWasShown()`, sent at once: the host brought its bars back by itself, so scrolling down sends them away again, 0.2.12; and `barWasHidden()`: the host sent them away by itself, so a push or a pull brings them back, 0.2.13) and what the reader last said (`currentVerse`, `scrollOffset`, `selection`, `focusedVerse`, `isAtEnd`), observable by the host's views. |
| events | `ScriptureViewerEvents` | the closures below. |

## The viewer reports

`onScroll(offset, verse)`, `onReachedEnd`, `onTap(TapTarget)` (a verse number, a word, a note letter or a link, with where it was and
what the markup said), `onGesture(.plainTap | .twoFingerTap | .swipeLeft | .swipeRight | .threeFingerDrag | .dragEnded)` (`.dragEnded` only when the configuration sets `reportsDragEnd`: Automatic Fullscreen goes fullscreen on it),
`onPull(.previousChapter | .nextChapter)`, `onChromeRequest(.show | .hide)` (the scroll rule for the host's bars; also a push past the end of the text, or on a text too short to scroll, which shows or hides them, and a pull down past the top, which shows them; a new text that replaces one on show settles them, away for a text longer than the view, there for one that fits; no longer a tap or a touch near the bottom; the host decides; iOS from 0.2.8 and 0.2.9, Android from 0.2.10); `onShare(text)` replaces the platform's own share sheet,
`onSelectionChange(ScriptureSelection?)` (UTF-16 start and length, and the verses touched), `onMenuItem(id, selection)`, `onSelectionMenu(selection)` (with `hostSelectionMenu`: the platform would show its selection menu now; the controller's `frameOfSelection()` says where the selection is, in the window's coordinates: on iOS the controller's own, on Android the Compose package's extension, as `frameOfVerse`; it is sent again when the reader lets go of a handle, and on iOS when a scroll that put the menu away ends), `onSelectionMenuHide()` (with `hostSelectionMenu`: the platform would put its menu away now, while the reader changes the selection: on iOS as a touch on the text begins with something selected, a handle taken up or a scroll, on Android as a dragged handle moves the selection; the host's menu goes until the next `onSelectionMenu`, 0.3.3).
It asks one question: `referenceLine(verses)`, the line put above copied text (`canHideChrome()` is kept so hosts that set it still build, and is no longer asked: iOS from 0.2.8, Android from 0.2.10).

## What the viewer does itself

Draws the text and its styles; scrolls; keeps the verse at the top; dims all but a focused verse; draws highlights and the selection;
finds the tap target at a point; copies the selection as the reader's copy (the core's `copiedText`: markers and note letters dropped,
verse numbers set apart, plus the reference line when the selection takes in a verse number: a word or phrase alone is copied as it is). A new text starts at its top; the same text in another theme (night mode, a font,
a size) keeps the reader's place: the verse at the top stays at the top, and the very top stays the very top. The focus, the selection
and the highlights go in both cases, and the host's highlights are painted again. It opens no screen, resolves no lookup, reads no
preference, and posts no notification.

## What leaves the component, and where it goes

| Today (iOS component) | Becomes |
|---|---|
| The old UIKit `ScriptureViewer` class (the container) and its detail pane (`DetailPaneView`, Back history) | The host: a SwiftUI sheet or pane showing a `ScriptureViewer` with `scrolls = false`. |
| `ScriptureHost.content` (`EBStudyResolver` as the content source), `openLink`, `labels` | The host handles `onTap`, builds the `ScriptureText` for the pane with the core, opens links itself, and supplies the menu item titles. |
| `ScriptureHost.barControl`, `hidesTabBarOnScroll`, `ScriptureBarScrollRule` | Done (plan D165): `onChromeRequest` and `canHideChrome`; the rule is in the portable core, and `ScriptureHost` is gone. |
| `autoFullscreenMode`, `scriptureTextViewDidTapPlainText` | The host's meaning for `.plainTap`. |
| `bookmarkMenuTitle`, `scriptureTextViewOffersBookmark`, `bookmarkVersesFrom` | `menuItems` and `onMenuItem`. |
| `copyReference` closure | `referenceLine`. |
| `setupRefreshViews(top, bottom)` | `topInset` and `bottomInset`. |
| `setBookmarkHighlights`, `highlightSearchTerms`, `highlightStrongs` | `ScriptureHighlights`. |
| `scrollToVerse`, `focusVerse`, `clearVerseFocus`, `verseAtTop`, offsets | The controller and `onScroll`. |
| `ScriptureTextTheme` (UIKit fonts and colours) | Stays as the iOS realisation of `ScriptureViewerTheme`. |
| `ScriptureBookNavigator` (UIKit collection view) | Done (plan D165): `EBBookNavigator` in the app, SwiftUI over the core's `BookNavigatorState` and `BookNavigatorGrid`. |

## Implementations

- **iOS (built 2026-11-14):** `Sources/ScriptureViewer/ScriptureViewer.swift`, a SwiftUI `UIViewRepresentable` named `ScriptureViewer` over
  `ScriptureTextView`. A coordinator turns the text view's delegate calls into the contract's events and the controller's commands into
  the text view's calls; `ScriptureTextTheme(_: ScriptureViewerTheme)` realises the theme (the contract's font size is in CSS points).
  The old UIKit container, with its detail pane, is gone: the host shows its own pane (plan D160, D161, D162). The dictionary entry, the
  devotional and the Bible and Commentary readers all use the view.
- **Android (built 2026-11-16):** `Android/scriptureviewer`, a composable named `ScriptureViewer` (package `scripture.viewer.compose`) over
  `ScriptureTextView`, a selectable `TextView` holding the chapter as one `Spannable` in a `NestedScrollView`, hosted by `AndroidView`
  (plan D185). A bridge does what the iOS coordinator does. The contract types and the bar rule are this folder's Swift, transpiled by
  Skip (package `scripture.text`), so both platforms and the Skip-built host use the same ones. Seventeen instrumented tests run it against
  Psalm 119 on an emulator; what differs from iOS, what was measured and what is left is in `Android/README.md`. The package is a Skip
  package. A native Android app calls the composable (`scripture.viewer.compose.ScriptureViewer`) directly, and the ScriptureViewer module
  needs no SkipUI. A Skip-built app whose shared screens are SwiftUI names the viewer through the `ScriptureViewerSkipUI` product: the
  same struct with a `ComposeView` around the composable as its body, the only part of the package that depends on SkipUI.

## Open points

1. **Android accessibility:** with the `TextView` the chapter is one text node, not an edit box, and can be moved through by word, line
   and paragraph. Still open: listening to it with TalkBack, and navigation by verse.
2. **Android taps:** settled with the `TextView`: the view watches the touches without taking them, finds the character from the
   layout and asks the model for the tap target; selection and scrolling carry on beside it.
3. **iOS navigation bar:** `setContentScrollView` ties the bar's scroll-edge effect to the text view; a SwiftUI wrapper needs a
   view-controller representable, or accepts the plainer bar.
4. **Observation:** settled: with SkipModel the controller transpiles, its properties become Compose state, and a composable that
   reads `currentVerse` follows the scroll (tested). The SwiftUI view a Skip-built app's shared code names is in the
   `ScriptureViewerSkipUI` product, a `ComposeView` around the composable.
5. **Sizing:** done on both: `scrolls = false` takes the text's height (SwiftUI `sizeThatFits` on iOS, the view's measured height on
   Android).
6. **The detail pane in the host:** history and Back inside the pane become the host's job.

## Order of work

1. This contract (done), then the SwiftUI `ScriptureViewer` view on iOS over the current text view (done 2026-11-14).
2. Move the portable pieces into the core (`ScriptureBarScrollRule`, a portable theme conversion): not yet.
3. Convert one screen that hosts a viewer (the dictionary entry) to the reader, as the proof (done 2026-11-14, with its own SwiftUI detail pane).
4. The other screens that host viewers: devotional and the Bible and Commentary readers done 2026-11-14 (the container is removed); module info and unlock were not on the container. The presenter and the shell remain UIKit.
