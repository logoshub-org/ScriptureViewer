# ScriptureViewer for Android

The Android realisation of the [viewer contract](../ScriptureViewerContract.md): a composable named `ScriptureViewer` that takes the same
values as the iOS view and reports through the same events.

```kotlin
ScriptureViewer(text = chapter, theme = theme, highlights = marks, configuration = setup, controller = controller, events = events)
```

Underneath it is a selectable `TextView` holding the chapter as one `Spannable`, in a `NestedScrollView`, hosted by Compose's
`AndroidView` (plan D185). The text is eBiblia's `EbScriptureText`, and its rules (what a tap lands on, what a copy gives, where a
highlight paints) and the style sheet are eBiblia's, from its Android library (`org.logoshub:ebiblia`). The contract types
(`ScriptureViewerTheme`, `ScriptureViewerController`, `ScriptureViewerEvents` and the rest) and the bar rule are package
`scripture.viewer`: the Swift contract (`../Sources/ScriptureViewer/ScriptureViewerContract.swift`, `ScriptureBarScrollRule.swift`)
written in Kotlin, with the same names and rules (0.7.0; until 0.6.0 Skip transpiled them). The viewer's own Kotlin is package
`scripture.viewer.compose`.

## What is here

| | |
|---|---|
| `scriptureviewer/` | The library, `org.logoshub:scriptureviewer`. `scripture/viewer/`: the contract and the bar rule. `scripture/viewer/compose/`: `AndroidScriptureViewer.kt` (the composable and the bridge to the contract), `AndroidTextView.kt` (the view: scrolling, verse geometry, taps, gestures, selection menu, copy, highlights, focus), `AndroidTextStyler.kt` (the text to a `Spannable`), `AndroidTextTheme.kt` (colours, typeface and sizes in pixels). |
| `scriptureviewer/src/test/` | The contract's tests on the JVM: the controller and the bar rule, case for case the Swift's. |
| `scriptureviewer/src/androidTest/` | The viewer's tests, run on a device or an emulator. |
| `demo/` | An app to try it by hand: Psalm 119 between two Compose bars that come and go as the viewer asks. |
| `shared/` | Psalm 119 read from eBiblia's text JSON (`EbScriptureText.fromJson`), for the demo and the tests. |
| `tools/fetch-ebiblia.sh` | Fetches eBiblia's Android library from its release, with a checksum, into the Maven folder the build reads. |

## Build and test

eBiblia's Android library first, once per version (`gradle.properties` and the script name it, and must agree):

```
tools/fetch-ebiblia.sh
```

Then, with `JAVA_HOME` (a JDK 17 or later, for example Android Studio's `jbr`) and the Android SDK (`ANDROID_HOME`, or `sdk.dir` in
`local.properties`):

```
./gradlew :scriptureviewer:testDebugUnitTest            # the contract's tests, on this computer's JVM
./gradlew :scriptureviewer:connectedDebugAndroidTest     # the viewer's tests: needs a running emulator or a device
./gradlew :demo:installDebug
./gradlew :scriptureviewer:publishReleasePublicationToReleaseRepository -PscriptureViewerVersion=0.7.0   # the Maven folder, in build/maven
```

CI runs the contract's tests and the builds on every push, and the instrumented tests in the job "Viewer on an Android emulator"
(`.github/workflows/ci.yml`) on an API 34 emulator (ReactiveCircus/android-emulator-runner). Before the tests the job turns off
animations, unlocks the screen, closes system dialogs and sets `hide_error_dialogs`; the long-press test also waits for its window to have
focus (a freshly booted emulator can show "System UI isn't responding" in front of it), and while it looks for the selection menu presses
Wait on any such dialog (on 2026-11-19 "Pixel Launcher isn't responding" covered the menu), and the copy test checks what Copy hands the clipboard through the
view's `putOnClipboard` rather than reading the clipboard back, which Android allows only to the window with focus.

The demo and the tests read Psalm 119 as eBiblia's text JSON from the iOS tests' fixtures (`../Tests/ScriptureViewerTests/Fixtures`).
The plugin versions (Android Gradle plugin 9.2.0, Kotlin 2.3.0) are the ones PocketSword's Android app builds with.

## Using it in an app

A release's `ScriptureViewer-android-<version>-maven.zip` (with its SHA-256) is a Maven folder holding `org.logoshub:scriptureviewer`.
Unzip it beside eBiblia's (`eBiblia-android-<version>-maven.zip`), name both folders as Maven repositories in the app's settings, and
depend on `org.logoshub:scriptureviewer:<version>`, whose POM brings the eBiblia it was built on. Neither needs a keep rule of the app's:
eBiblia's library carries the rules its native calls need.

## How it differs from the iOS view

- **Units.** Offsets (`onScroll`, `scroll(toOffset:)`, the controller's `scrollOffset`) and insets are in dp, where iOS has points. The
  theme's font size is in CSS points on both; here one CSS point is 4/3 sp, so the text also follows the system's font size setting.
- **The verse at the top** is the first verse that begins on the top line, or the verse that line is part of. (iOS takes the verse at the
  start of the top paragraph.) A scroll to a verse reports that verse, and scrolling to the verse reported moves nothing.
- **A pull** past the top or the end is measured by how far the finger goes on (130 dp, 260 dp on the wide layout), since an Android
  scroll view does not follow a pull the way an iOS one does.
- **The end of the text** is also reported when the reader drags at the end, because nothing scrolls there to say so.
- **The controller's `isAtEnd`** goes back to false when a new text is shown.
- **The selection menu** shows the host's items first, then the system's Copy, Share and Select all; Copy and Share give the reader's
  copy (eBiblia's `copiedText`, with the host's reference line).
- **Fonts.** The preference's font names come from the iOS list: serif and monospaced ones get Android's serif and monospace families,
  a family Android knows by name is used as it is, and anything else is the system's sans serif.

## Measured (2026-11-16)

On the Android 17 emulator (arm64, 1080 by 2400) on an M-series Mac, which is not a mid-range phone:

| | Psalm 119 | With Strong's and morphology markers |
|---|---|---|
| Text | 13,599 characters, 340 lines | 21,509 characters, 491 lines |
| Styling (model to `Spannable`) | 6 ms | 19 ms |
| Measure and layout | 7 ms | 17 ms |

Reading a chapter from eBiblia's encoded text with its paragraph blocks (`EbScriptureText.fromEncoded` and
`EbStyleSheet.resolveBlocks`) took 0.25–0.28 ms warm on that emulator with eBiblia 0.7.1, about four times quicker than ScriptureViewer
0.6.0's own reader (2026-12-13, release build, the texts of the benchmark that compared them, Psalm 119 among them).

Scrolling the chapter by hand for five seconds drew 351 frames with 1 janky (0.3%). A highlight change adds and removes spans and
requests no layout (the `Layout` object stays the same one); painting 176 bookmarked verses and 251 search hits at once took 125 ms.

## Not done yet

- **A real device and TalkBack.** The text is exposed to accessibility as one `TextView` (not an edit box) that can be moved through by
  word, line and paragraph, which a test checks; nobody has listened to it with TalkBack, and there is no navigation by verse. The
  instrumented tests and the timings above are the emulator's.
- **Two- and three-finger gestures** are implemented and their rules tested, but not driven by real touches.
