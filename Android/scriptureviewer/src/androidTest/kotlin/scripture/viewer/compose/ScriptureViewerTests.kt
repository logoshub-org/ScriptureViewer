// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

package scripture.viewer.compose

import android.os.ParcelFileDescriptor
import android.os.SystemClock
import android.text.Layout
import android.text.Spanned
import android.util.Log
import android.view.View
import android.view.ViewGroup
import android.view.accessibility.AccessibilityNodeInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.StaleObjectException
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.Until
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import scripture.text.ScriptureHighlights
import scripture.text.ScriptureMenuItem
import scripture.text.ScriptureSelection
import scripture.text.ScriptureText
import scripture.text.ScriptureViewerChromeRequest
import scripture.text.ScriptureViewerConfiguration
import scripture.text.ScriptureViewerController
import scripture.text.ScriptureViewerEvents
import scripture.text.ScriptureViewerGesture
import scripture.text.ScriptureViewerPage
import scripture.text.ScriptureViewerPull
import scripture.text.ScriptureViewerTheme
import scripture.text.TapKind
import scripture.text.TapTarget
import scripture.viewer.sample.SampleChapter
import kotlin.math.abs
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * The Android viewer against the contract, on a device or an emulator, with Psalm 119 of the KJV parsed there by the transpiled
 * core. The list is the iOS `ScriptureViewerViewTests` plus what plan D185 asked to be proved for a `TextView` inside Compose.
 */
@RunWith(AndroidJUnit4::class)
class ScriptureViewerTests {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    /** What a host screen holds: the contract's values as state, the controller, and a record of every event. */
    private class Host {
        var text by mutableStateOf(ScriptureText())
        var theme by mutableStateOf(ScriptureViewerTheme())
        var highlights by mutableStateOf(ScriptureHighlights())
        var configuration by mutableStateOf(ScriptureViewerConfiguration())
        val controller = ScriptureViewerController()
        val events = ScriptureViewerEvents()

        val taps = ArrayList<TapTarget>()
        val gestures = ArrayList<ScriptureViewerGesture>()
        val pulls = ArrayList<ScriptureViewerPull>()
        val chrome = ArrayList<ScriptureViewerChromeRequest>()
        val scrolls = ArrayList<Pair<Double, Int>>()
        val selections = ArrayList<ScriptureSelection?>()
        val menu = ArrayList<Pair<String, ScriptureSelection>>()
        var ends = 0
        var mayHideChrome = false

        init {
            events.onTap = { taps.add(it) }
            events.onGesture = { gestures.add(it) }
            events.onPull = { pulls.add(it) }
            events.onScroll = { offset, verse -> scrolls.add(offset to verse) }
            events.onSelectionChange = { selections.add(it) }
            events.onMenuItem = { id, selection -> menu.add(id to selection) }
            events.onReachedEnd = { ends += 1 }
            events.referenceLine = { verses -> "Psalms 119:${verses.start}–${verses.endInclusive} (KJV)" }
        }

        fun listenForChrome() {
            events.onChromeRequest = { chrome.add(it) }
            events.canHideChrome = { mayHideChrome }
        }
    }

    private val assets get() = InstrumentationRegistry.getInstrumentation().context.assets
    private val psalm: ScriptureText by lazy { SampleChapter.psalm119(assets) }
    private val psalmWithMarkers: ScriptureText by lazy { SampleChapter.psalm119(assets, markers = true) }

    private fun show(host: Host) {
        compose.setContent {
            Box(Modifier.fillMaxSize()) {
                ScriptureViewer(text = host.text, modifier = Modifier.fillMaxSize().testTag("viewer"), theme = host.theme,
                                highlights = host.highlights, configuration = host.configuration, controller = host.controller, events = host.events)
                // A host view that reads the controller's observable state.
                BasicText(host.controller.currentVerse.toString(), Modifier.testTag("verse"))
            }
        }
        compose.waitForIdle()
    }

    private fun showPsalm(configure: Host.() -> Unit = {}): Host {
        val host = Host()
        host.text = psalm
        host.configure()
        show(host)
        return host
    }

    private fun viewer(): ScriptureTextView {
        fun find(view: View): ScriptureTextView? {
            if (view is ScriptureTextView) return view
            if (view is ViewGroup) for (index in 0 until view.childCount) find(view.getChildAt(index))?.let { return it }
            return null
        }
        return compose.runOnUiThread<ScriptureTextView> { find(compose.activity.window.decorView)!! }
    }

    private fun <T> onMain(block: () -> T): T {
        compose.waitForIdle()
        return compose.runOnUiThread<T> { block() }
    }

    /** The centre of a character of the text, as a point of the viewer on screen. */
    private fun pointOfCharacter(view: ScriptureTextView, offset: Int): Offset = onMain {
        val rect = view.rectOfCharacter(offset)!!
        Offset(rect.centerX() + view.textView.totalPaddingLeft + view.textView.left + view.scroll.left,
               rect.centerY() + view.textView.totalPaddingTop + view.textView.top + view.scroll.top - view.scroll.scrollY)
    }

    /**
     * Makes sure the test's window is the one in front, with focus: what the device's own touches and the clipboard need. On a CI
     * emulator just booted, a system dialog ("System UI isn't responding") can sit in front of it. While it waits for focus this
     * closes system dialogs and answers Wait to an "isn't responding" dialog; if focus never comes it says which window has it.
     */
    private fun ensureWindowFocus() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val device = UiDevice.getInstance(instrumentation)
        fun shell(command: String): String =
            ParcelFileDescriptor.AutoCloseInputStream(instrumentation.uiAutomation.executeShellCommand(command))
                .bufferedReader().use { it.readText() }
        fun focused() = compose.runOnUiThread<Boolean> { compose.activity.hasWindowFocus() }
        val end = SystemClock.uptimeMillis() + 20_000
        while (!focused()) {
            if (SystemClock.uptimeMillis() > end) {
                val focus = shell("dumpsys window").lines().filter { it.contains("mCurrentFocus") || it.contains("mFocusedApp") }
                fail("the test's window never got focus; the focused window is: " + focus.joinToString(" | ") { it.trim() })
            }
            device.findObject(By.res("android", "aerr_wait"))?.click()
            shell("am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS")
            Thread.sleep(500)
        }
    }

    /**
     * An item of the selection menu: in its toolbar, or under its "More options" when the toolbar is too narrow for every item. Even
     * the host's items, which ask always to show, go there when the system's smart selection adds its own (Define, Translate).
     */
    private fun menuItem(device: UiDevice, title: String, click: Boolean = false): Boolean {
        // The toolbar is built again when smart selection's item arrives, a moment after the menu shows: a button found just before
        // is then gone (stale), and the search goes on. The overflow is opened only after the toolbar has had a while to settle
        // without the item, and closed again if the item is not in it either (the toolbar may have changed meanwhile).
        val end = SystemClock.uptimeMillis() + 20_000
        var lastChange = SystemClock.uptimeMillis()
        while (SystemClock.uptimeMillis() < end) {
            try {
                // A slow emulator's "… isn't responding" dialog covers the menu (seen on CI with the launcher): wait it out.
                device.findObject(By.res("android", "aerr_wait"))?.let {
                    it.click()
                    ensureWindowFocus()
                    lastChange = SystemClock.uptimeMillis()
                }
                device.findObject(By.text(title))?.let { item ->
                    if (click) item.click()
                    return true
                }
                val now = SystemClock.uptimeMillis()
                if (now - lastChange >= 2000) {
                    (device.findObject(By.desc("Close overflow")) ?: device.findObject(By.desc("More options")))?.let {
                        it.click()
                        lastChange = now
                    }
                }
            } catch (_: StaleObjectException) {
            }
            Thread.sleep(200)
        }
        return false
    }

    /** The texts and descriptions on screen outside the viewer's own text, for a failure message about a menu. */
    private fun labelsOnScreen(device: UiDevice): String {
        val any = java.util.regex.Pattern.compile("(?s).{1,40}")
        val texts = device.findObjects(By.text(any)).mapNotNull { it.text }
        val descriptions = device.findObjects(By.desc(any)).mapNotNull { it.contentDescription?.let { d -> "[$d]" } }
        return (texts + descriptions).distinct().joinToString(", ")
    }

    /** Waits until a fling has run out: the text has stopped moving. */
    private fun waitForRest(view: ScriptureTextView) {
        var last = -1
        compose.waitUntil(10_000) {
            Thread.sleep(250)
            val now = compose.runOnUiThread<Int> { view.scroll.scrollY }
            (now == last).also { last = now }
        }
        Thread.sleep(200)
    }

    private fun verseNumberStart(text: ScriptureText, verse: Int): Int {
        for (span in text.spans) {
            val attribute = span.attribute
            if (attribute is ScriptureText.Attribute.VerseNumberCase && attribute.associated0 == verse) return span.start
        }
        throw AssertionError("no verse number $verse")
    }

    // MARK: The text reaches the view

    @Test
    fun theTextAndTheThemeReachTheView() {
        val host = showPsalm { theme = ScriptureViewerTheme(nightMode = true, fontSize = 15.0) }
        val view = viewer()
        onMain {
            assertEquals(psalm.text, view.displayedText)
            assertEquals(psalm.text, view.textView.text.toString())
            assertTrue("a chapter of many lines", view.textView.layout.lineCount > 200)
            // The contract's size is in CSS points: 4/3 of a scaled pixel each.
            val metrics = view.resources.displayMetrics
            assertEquals(15.0f * 4 / 3 * metrics.density * view.resources.configuration.fontScale, view.textView.textSize, 0.5f)
            assertEquals(android.graphics.Color.WHITE, view.textView.currentTextColor)
            // The acrostic heading begins with a Hebrew letter and is still a left-to-right paragraph.
            val heading = psalm.text.indexOf("ALEPH")
            assertEquals(Layout.DIR_LEFT_TO_RIGHT, view.textView.layout.getParagraphDirection(view.textView.layout.getLineForOffset(heading)))
            assertEquals(1, host.controller.currentVerse)
        }
    }

    @Test
    fun aNewTextIsShownAndStartsAtItsTop() {
        val host = showPsalm()
        val view = viewer()
        host.controller.scroll(toVerse = 100)
        onMain { assertTrue(view.scroll.scrollY > 0) }
        host.text = ScriptureText(text = "Another entry.")
        onMain {
            assertEquals("Another entry.", view.displayedText)
            assertEquals(0, view.scroll.scrollY)
            assertEquals(0.0, host.controller.scrollOffset, 0.0)
        }
    }

    @Test
    fun anotherThemeKeepsTheReadersPlace() {
        val host = showPsalm()
        val view = viewer()
        host.controller.scroll(toVerse = 105)
        onMain { assertEquals(105, view.verseAtTop()) }
        // Night mode: the same text, styled again where the reader is.
        host.theme = ScriptureViewerTheme(nightMode = true)
        onMain {
            assertEquals(android.graphics.Color.WHITE, view.textView.currentTextColor)
            assertEquals(view.verseTop(105), view.scroll.scrollY)
            assertEquals(105, view.verseAtTop())
            assertEquals(105, host.controller.currentVerse)
            assertEquals(view.scroll.scrollY / view.resources.displayMetrics.density.toDouble(), host.controller.scrollOffset, 0.01)
        }
        // A bigger font moves every line; the verse at the top is still the reader's.
        host.theme = ScriptureViewerTheme(nightMode = true, fontSize = 20.0)
        onMain {
            assertEquals(view.verseTop(105), view.scroll.scrollY)
            assertEquals(105, host.controller.currentVerse)
        }
        // At the very top, the heading above verse 1 stays in view.
        host.controller.scroll(toOffset = 0.0)
        onMain { assertEquals(0, view.scroll.scrollY) }
        host.theme = ScriptureViewerTheme()
        onMain {
            assertEquals(0, view.scroll.scrollY)
            assertEquals(1, host.controller.currentVerse)
        }
    }

    // MARK: Verses

    /**
     * A tap that opens a panel over the foot of the viewer (0.3.1): a spot that will still show does not move the text; one the panel
     * will cover is brought up just above it, not to the top.
     */
    @Test
    fun revealScrollsOnlyWhenThePanelWouldCoverTheSpot() {
        val host = showPsalm()
        val view = viewer()
        host.controller.scroll(toVerse = 10)
        val covered = 200.0
        val (before, high, low) = onMain {
            val layout = view.textView.layout
            val pad = view.textView.totalPaddingTop
            val y = view.scroll.scrollY
            val visible = view.scroll.height - view.scroll.paddingTop - view.scroll.paddingBottom
            val high = layout.getLineStart(layout.getLineForVertical(y + view.scroll.paddingTop + visible / 4 - pad))
            val low = layout.getLineStart(layout.getLineForVertical(y + view.scroll.paddingTop + visible - 40 - pad))
            Triple(y, high, low)
        }
        host.controller.reveal(textOffset = high, coveredBelow = covered, animated = false)
        onMain { assertEquals("a spot that stays in view does not scroll", before, view.scroll.scrollY) }

        host.controller.reveal(textOffset = low, coveredBelow = covered, animated = false)
        onMain {
            val layout = view.textView.layout
            val line = layout.getLineForOffset(low)
            val lineBottom = view.textView.totalPaddingTop + layout.getLineBottom(line) - view.scroll.scrollY
            val panelTop = view.scroll.height - view.scroll.paddingBottom - (covered * view.resources.displayMetrics.density).roundToInt()
            assertTrue("the text moved", view.scroll.scrollY > before)
            assertTrue("the spot is above the panel", lineBottom <= panelTop)
            assertTrue("and only just: no further than it needed", lineBottom > panelTop - (24 * view.resources.displayMetrics.density))
        }
    }

    /** A word drawn as a link has a line of its own that stops short of each end, so two linked words side by side read apart (0.3.1). */
    @Test
    fun aLinkUnderlineStopsShortOfEachEndOfItsWord() {
        val host = showPsalm { theme = ScriptureViewerTheme(lexicalLinks = true) }
        val view = viewer()
        onMain {
            val text = view.textView
            val layout = text.layout
            val lines = text.linkUnderlines(0, min(8, layout.lineCount - 1)).map { it.first }
            assertTrue("the psalm's tagged words are underlined", lines.size >= 4)
            // side by side on one line: a gap wider than the space between the words
            val space = layout.paint.measureText(" ")
            val gaps = lines.sortedWith(compareBy({ it.top }, { it.left })).zipWithNext()
                .filter { (a, b) -> a.top == b.top }.map { (a, b) -> b.left - a.right }
            assertTrue("two linked words on a line", gaps.isNotEmpty())
            assertTrue("each gap is wider than a space: $gaps, a space $space", gaps.all { it > space })
            // and below the baseline of its line
            val first = lines.minByOrNull { it.top }!!
            val line = layout.getLineForVertical((first.top - text.totalPaddingTop).roundToInt())
            assertTrue(first.top > text.totalPaddingTop + layout.getLineBaseline(line))
        }
        // without lexicalLinks there are none
        onMain { host.theme = ScriptureViewerTheme() }
        onMain { assertTrue(view.textView.linkUnderlines(0, 8).isEmpty()) }
    }

    @Test
    fun scrollsToAnExactVerseAndKnowsTheVerseAtTheTop() {
        val host = showPsalm()
        val view = viewer()
        host.controller.scroll(toVerse = 105)
        val first = onMain {
            assertEquals(view.verseTop(105), view.scroll.scrollY)
            assertEquals(105, view.verseAtTop())
            assertEquals(105, host.controller.currentVerse)
            assertEquals(view.scroll.scrollY / view.resources.displayMetrics.density.toDouble(), host.controller.scrollOffset, 0.01)
            view.scroll.scrollY
        }
        // A host view that reads the controller follows it.
        compose.onNodeWithTag("verse").assertTextEquals("105")

        host.controller.scroll(toVerse = 1)
        onMain {
            assertEquals(view.verseTop(1), view.scroll.scrollY)
            assertEquals(1, view.verseAtTop())
        }
        // The last verse stops at the end of the chapter, as any scroll view does.
        host.controller.scroll(toVerse = 176)
        onMain { assertEquals(view.scroll.maxScroll, view.scroll.scrollY) }
        // And the same verse is the same place again.
        host.controller.scroll(toVerse = 105)
        onMain { assertEquals(first, view.scroll.scrollY) }

        // The offset the viewer reported brings the text back to where it was.
        val offset = host.controller.scrollOffset
        host.controller.scroll(toVerse = 1)
        host.controller.scroll(toOffset = offset)
        onMain {
            assertEquals(first, view.scroll.scrollY)
            assertEquals(105, host.controller.currentVerse)
        }
    }

    @Test
    fun commandsSentWithANewTextAreHeldUntilItIsShown() {
        val host = showPsalm()
        val view = viewer()
        // The host changes the text and asks for a verse in the same breath.
        compose.runOnUiThread {
            host.controller.willShowNewText()
            host.text = psalmWithMarkers
            host.controller.scroll(toVerse = 105)
        }
        onMain {
            assertEquals(psalmWithMarkers.text, view.displayedText)
            assertEquals(view.verseTop(105), view.scroll.scrollY)
            assertEquals(105, host.controller.currentVerse)
        }
    }

    @Test
    fun focusDimsTheTextAroundAVerseUntilTheReaderScrolls() {
        val host = showPsalm()
        val view = viewer()
        host.controller.focus(verse = 50)
        val verse = psalm.verseRange(containing = 50)!!
        onMain {
            assertEquals(50, view.focusedVerse)
            assertEquals(listOf(0 to verse.start, verse.start + verse.length to psalm.text.length - verse.start - verse.length), view.dimmedRanges)
            // Near the top, with a little space above it.
            val above = view.verseTop(50)!! - view.scroll.scrollY
            val density = view.resources.displayMetrics.density
            assertTrue("space above the verse: $above", above >= 24 * density - 1 && above <= 96 * density + 1)
        }
        compose.onNodeWithTag("viewer").performTouchInput { swipe(Offset(centerX, height * 0.7f), Offset(centerX, height * 0.4f), 200) }
        compose.waitUntil(10_000) { compose.runOnUiThread<Boolean> { view.focusedVerse == null } }
        onMain { assertTrue(view.dimmedRanges.isEmpty()) }

        host.controller.focus(verse = 60)
        onMain { assertEquals(60, view.focusedVerse) }
        host.controller.clearFocus()
        onMain { assertNull(view.focusedVerse) }
    }

    // MARK: Highlights

    /** Every place [words] (a pattern) stands in the psalm, as a host's library would give them. */
    private fun marks(words: String): skip.lib.Array<ScriptureHighlights.Mark> =
        skip.lib.Array(Regex(words).findAll(psalm.text).map { ScriptureHighlights.Mark(start = it.range.first, length = it.value.length) }.toList())

    @Test
    fun highlightsArePaintedWithoutANewLayout() {
        val host = showPsalm()
        val view = viewer()
        host.controller.scroll(toVerse = 105)
        val before = onMain { Triple(view.textView.layout, view.scroll.scrollY, view.textView.height) }

        host.highlights = ScriptureHighlights(bookmarks = skip.lib.Array(listOf(ScriptureHighlights.Verse(verse = 105, hexColour = "#3478F6"))),
                                              searchMarks = marks("lamp"))
        onMain {
            assertSame("the layout the text had", before.first, view.textView.layout)
            assertFalse(view.textView.isLayoutRequested)
            assertEquals(before.second, view.scroll.scrollY)
            assertEquals(before.third, view.textView.height)
            val painted = view.paintedHighlights.map { (start, length) -> psalm.text.substring(start, start + length) }
            assertTrue("the verse with its number: $painted", painted.any { it.startsWith("105") && it.contains("Thy word") && it.contains("light unto my path") })
            assertTrue("the search word: $painted", painted.contains("lamp"))
            val spanned = view.textView.text as Spanned
            assertEquals(2, spanned.getSpans(0, spanned.length, HighlightBackgroundSpan::class.java).size)
            assertEquals(1, spanned.getSpans(0, spanned.length, HighlightTextSpan::class.java).size)
        }

        // Another search's marks replace the last one's; a range outside the text is not painted.
        host.highlights = ScriptureHighlights(searchMarks = skip.lib.Array(kotlinList(marks("Blessed")) +
                ScriptureHighlights.Mark(start = psalm.text.length, length = 7)))
        onMain {
            assertSame(before.first, view.textView.layout)
            val painted = view.paintedHighlights.map { (start, length) -> psalm.text.substring(start, start + length) }
            assertTrue("$painted", painted.isNotEmpty() && painted.all { it == "Blessed" })
        }

        host.highlights = ScriptureHighlights()
        onMain {
            assertTrue(view.paintedHighlights.isEmpty())
            val spanned = view.textView.text as Spanned
            assertEquals(0, spanned.getSpans(0, spanned.length, HighlightBackgroundSpan::class.java).size)
            assertSame(before.first, view.textView.layout)
        }
    }

    // MARK: Taps

    @Test
    fun findsTheTapTargetUnderAPoint() {
        showPsalm()
        val view = viewer()
        onMain {
            fun target(offset: Int): TapTarget? {
                val rect = view.rectOfCharacter(offset)!!
                return view.tapTarget(rect.centerX() + view.textView.totalPaddingLeft, rect.centerY() + view.textView.totalPaddingTop)
            }
            val number = target(verseNumberStart(psalm, 3))!!
            assertEquals(TapKind.verse, number.kind)
            assertEquals("3", number.key)

            // A word with a Strong's number of its own.
            val word = target(psalm.text.indexOf("Blessed") + 3)!!
            assertEquals(TapKind.word, word.kind)
            assertEquals(1, word.context.verse)
            // a leading zero is not part of the number (0.3.0's typed Strong's numbers): <H0835> is H835
            assertTrue(word.key, word.key.contains("H835"))

            // A word the translators added carries nothing.
            val added = psalm.text.indexOf(" are ") + 2
            assertNull(target(added))
        }
    }

    @Test
    fun aTapOnAVerseNumberIsReportedAndAPlainTapIsAGesture() {
        val host = showPsalm()
        val view = viewer()
        host.controller.scroll(toVerse = 100)
        val onNumber = pointOfCharacter(view, verseNumberStart(psalm, 105))
        compose.onNodeWithTag("viewer").performTouchInput { click(onNumber) }
        compose.waitUntil(10_000) { host.taps.isNotEmpty() }
        assertEquals(TapKind.verse, host.taps.last().kind)
        assertEquals("105", host.taps.last().key)
        // A verse number is not plain text: no plain tap follows it.
        Thread.sleep(600)
        assertTrue(host.gestures.isEmpty())

        // A word the translators added ("are" in verse 2) is plain text.
        onMain { view.scroll.scrollTo(0, 0) }
        val onPlain = pointOfCharacter(view, psalm.text.indexOf("Blessed are they") + 9)
        compose.onNodeWithTag("viewer").performTouchInput { click(onPlain) }
        compose.waitUntil(10_000) { host.gestures.isNotEmpty() }
        assertEquals(listOf(ScriptureViewerGesture.plainTap), host.gestures)
        assertEquals(1, host.taps.size)
    }

    // MARK: Selection, the menu and copy

    @Test
    fun theSelectionIsReportedAndCopiedAsTheReaderCopies() {
        val host = showPsalm { configuration = ScriptureViewerConfiguration(menuItems = skip.lib.Array(listOf(ScriptureMenuItem(id = "bookmark", title = "Add Bookmark")))) }
        val view = viewer()
        val from = psalm.verseRange(containing = 9)!!
        val to = psalm.verseRange(containing = 11)!!
        val length = to.start + to.length - from.start
        onMain { view.select(from.start, length) }
        onMain {
            val selection = host.controller.selection!!
            assertEquals(from.start, selection.start)
            assertEquals(length, selection.length)
            assertEquals(9..11, selection.verses)
            assertEquals(selection, host.selections.last())

            val copied = view.copiedSelection()!!
            assertEquals("Psalms 119:9–11 (KJV)\n" + psalm.copiedText(utf16Start = from.start, length = length).text, copied)
            assertTrue("the numbers set apart: $copied", copied.contains("\n9 Wherewithal") && copied.contains(" 10 With my whole heart"))

            // The system's Copy puts that text on the clipboard, not the characters on screen. (What it puts there, seen through the
            // view's hook: reading the clipboard back needs the window to have focus, which an emulator on CI does not always give.)
            var onClipboard: String? = null
            val put = view.textView.putOnClipboard
            view.textView.putOnClipboard = { onClipboard = it }
            assertTrue(view.textView.onTextContextMenuItem(android.R.id.copy))
            view.textView.putOnClipboard = put
            assertEquals(copied, onClipboard)
        }

        // An item the host added to the menu, chosen on a selection.
        onMain { view.select(from.start, length) }
        onMain { view.chooseMenuItem("bookmark") }
        assertEquals("bookmark", host.menu.last().first)
        assertEquals(9..11, host.menu.last().second.verses)

        host.controller.clearSelection()
        onMain {
            assertNull(host.controller.selection)
            assertNull(host.selections.last())
            assertEquals(0, view.selectedRange.second)
        }
    }

    @Test
    fun aLongPressSelectsAndTheMenuHasTheHostsItemAndShare() {
        val shared = ArrayList<String>()
        val host = showPsalm {
            configuration = ScriptureViewerConfiguration(menuItems = skip.lib.Array(listOf(ScriptureMenuItem(id = "bookmark", title = "Add Bookmark"))))
            events.onShare = { shared.add(it) }
        }
        val view = viewer()
        // A press held in real time (the test clock of Compose does not make the text view wait): the device does it, through the
        // whole screen, so the test's window must be the one in front.
        ensureWindowFocus()
        val device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation())
        val onWord = pointOfCharacter(view, psalm.text.indexOf("undefiled") + 4)
        val onScreen = onMain { IntArray(2).also { view.getLocationOnScreen(it) } }
        val x = onScreen[0] + onWord.x.roundToInt()
        val y = onScreen[1] + onWord.y.roundToInt()
        device.swipe(x, y, x, y, 200)
        compose.waitUntil(10_000) { host.selections.lastOrNull() != null }
        val selection = host.selections.last()!!
        assertEquals("undefiled", psalm.text.substring(selection.start, selection.start + selection.length))
        assertEquals(1..1, selection.verses)
        // No tap and no plain tap came of it.
        assertTrue(host.taps.isEmpty())

        if (!menuItem(device, "Add Bookmark", click = true)) fail("the host's item is not in the selection menu; on screen: ${labelsOnScreen(device)}")
        compose.waitUntil(10_000) { host.menu.isNotEmpty() }
        assertEquals("bookmark", host.menu.last().first)
        assertEquals(1..1, host.menu.last().second.verses)
        // The system's Copy is in the same menu (the host's item does not close it).
        if (!menuItem(device, "Copy")) fail("the system's Copy is not in the selection menu; on screen: ${labelsOnScreen(device)}")

        // Share hands the host the text as copied: a word without a verse number has no reference line (0.5.1).
        onMain { assertTrue(view.textView.onTextContextMenuItem(android.R.id.shareText)) }
        assertEquals(listOf("undefiled"), shared)
    }

    @Test
    fun aHostWithItsOwnSelectionMenuIsToldAndThePlatformsMenuStaysEmpty() {
        val asked = ArrayList<ScriptureSelection>()
        val host = showPsalm {
            configuration = ScriptureViewerConfiguration(hostSelectionMenu = true)
            events.onSelectionMenu = { asked.add(it) }
        }
        val view = viewer()
        ensureWindowFocus()
        val device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation())
        val onWord = pointOfCharacter(view, psalm.text.indexOf("undefiled") + 4)
        val onScreen = onMain { IntArray(2).also { view.getLocationOnScreen(it) } }
        val x = onScreen[0] + onWord.x.roundToInt()
        val y = onScreen[1] + onWord.y.roundToInt()
        device.swipe(x, y, x, y, 200)
        compose.waitUntil(10_000) { asked.isNotEmpty() }
        val selection = asked.last()
        assertEquals("undefiled", psalm.text.substring(selection.start, selection.start + selection.length))
        assertEquals(1..1, selection.verses)
        // where it is, for the host's menu: on the word's line, in the window
        onMain {
            val frame = host.controller.frameOfSelection()!!
            val origin = IntArray(2).also { view.getLocationInWindow(it) }
            assertTrue("frame $frame", frame.top >= origin[1] && frame.bottom > frame.top && frame.right > frame.left)
        }
        // the platform's menu has nothing in it: no Copy, and none of the smart selection's items
        Thread.sleep(1500)
        assertTrue("on screen: ${labelsOnScreen(device)}", device.findObject(By.text("Copy")) == null)
        // on the main thread: the handles are windows of their own, which only it may take down
        onMain { host.controller.clearSelection() }
        onMain { assertNull(host.controller.frameOfSelection()) }
    }

    // MARK: Scrolling by hand, the bars and the end

    @Test
    fun scrollingByHandReportsTheVerseAndAsksForTheBars() {
        val host = showPsalm {
            listenForChrome()
            configuration = ScriptureViewerConfiguration(topInset = 56.0, bottomInset = 44.0)
        }
        val view = viewer()
        onMain {
            // The insets are space the text rests clear of.
            val density = view.resources.displayMetrics.density
            assertEquals((56 * density).roundToInt(), view.scroll.paddingTop)
            assertEquals((44 * density).roundToInt(), view.scroll.paddingBottom)
            assertEquals(0, view.scroll.scrollY)
        }
        val node = compose.onNodeWithTag("viewer")
        node.performTouchInput { swipe(Offset(centerX, height * 0.6f), Offset(centerX, height * 0.2f), 300) }
        compose.waitUntil(10_000) { host.chrome.isNotEmpty() }
        assertEquals("requests ${host.chrome}, scrolls ${host.scrolls}", ScriptureViewerChromeRequest.hide, host.chrome.first())
        compose.waitUntil(10_000) { host.scrolls.isNotEmpty() && host.controller.currentVerse > 1 }
        // The fling goes on after the finger lifts: compare once the text has stopped, or the verse read here and the one a host view
        // shows a moment later can differ (8 and 10 on a slower emulator).
        waitForRest(view)
        onMain {
            assertEquals(view.verseAtTop(), host.controller.currentVerse)
            assertEquals(host.scrolls.last().second, host.controller.currentVerse)
        }
        compose.onNodeWithTag("verse").assertTextEquals(host.controller.currentVerse.toString())

        // Up again brings the bars back.
        Thread.sleep(400)
        node.performTouchInput { swipe(Offset(centerX, height * 0.3f), Offset(centerX, height * 0.6f), 300) }
        compose.waitUntil(10_000) { host.chrome.last() == ScriptureViewerChromeRequest.show }

        // A tap on the text leaves them as they are, even when the host would allow them to go (0.2.10). (On a word: a word with
        // lexical data is reported as a tap and still counts as plain text.)
        waitForRest(view)
        host.mayHideChrome = true
        val requests = host.chrome.size
        host.controller.scroll(toVerse = 1)
        val onWord = pointOfCharacter(view, psalm.text.indexOf("undefiled") + 4)
        node.performTouchInput { click(onWord) }
        compose.waitUntil(10_000) { host.gestures.contains(ScriptureViewerGesture.plainTap) }
        Thread.sleep(400)
        assertEquals(requests, host.chrome.size)
        assertEquals(TapKind.word, host.taps.last().kind)
    }

    @Test
    fun aPushOnATextTooShortToScrollShowsOrHidesTheBarOncePerDrag() {
        val host = Host()
        host.text = ScriptureText(text = "A short text.")
        host.listenForChrome()
        show(host)
        val node = compose.onNodeWithTag("viewer")
        // a push up: the text cannot move, so it is a push past its end; the bar goes, once, however far the finger travels
        node.performTouchInput { swipe(Offset(centerX, height * 0.8f), Offset(centerX, height * 0.2f), 400) }
        compose.waitUntil(10_000) { host.chrome.isNotEmpty() }
        Thread.sleep(300)
        assertEquals(listOf(ScriptureViewerChromeRequest.hide), host.chrome)
        // the next push brings it back
        node.performTouchInput { swipe(Offset(centerX, height * 0.8f), Offset(centerX, height * 0.2f), 400) }
        compose.waitUntil(10_000) { host.chrome.size == 2 }
        assertEquals(ScriptureViewerChromeRequest.show, host.chrome.last())
    }

    /** With the push past the end off (0.2.12, `barFollowsPushPastEnd`), a push on a text too short to scroll asks nothing. */
    @Test
    fun withThePushOffAPushOnAShortTextLeavesTheBar() {
        val host = Host()
        host.text = ScriptureText(text = "A short text.")
        host.configuration = ScriptureViewerConfiguration(barFollowsPushPastEnd = false)
        host.listenForChrome()
        show(host)
        val node = compose.onNodeWithTag("viewer")
        node.performTouchInput { swipe(Offset(centerX, height * 0.8f), Offset(centerX, height * 0.2f), 400) }
        Thread.sleep(800)
        assertEquals(emptyList<ScriptureViewerChromeRequest>(), host.chrome.toList())
    }

    /** A pull at the top that toggles the bar (0.2.13): on a text too short to scroll, a pull down hides it and the next shows it. */
    @Test
    fun aPullAtTheTopTogglesTheBarWhenTheHostAsks() {
        val host = Host()
        host.text = ScriptureText(text = "A short text.")
        host.configuration = ScriptureViewerConfiguration(barTogglesOnPullAtTop = true)
        host.listenForChrome()
        show(host)
        val node = compose.onNodeWithTag("viewer")
        node.performTouchInput { swipe(Offset(centerX, height * 0.2f), Offset(centerX, height * 0.8f), 400) }
        compose.waitUntil(10_000) { host.chrome.isNotEmpty() }
        Thread.sleep(300)
        assertEquals(listOf(ScriptureViewerChromeRequest.hide), host.chrome.toList())
        node.performTouchInput { swipe(Offset(centerX, height * 0.2f), Offset(centerX, height * 0.8f), 400) }
        compose.waitUntil(10_000) { host.chrome.size == 2 }
        assertEquals(ScriptureViewerChromeRequest.show, host.chrome.last())
    }

    @Test
    fun aPullDownAtTheTopShowsTheBar() {
        val host = showPsalm { listenForChrome() }
        val node = compose.onNodeWithTag("viewer")
        node.performTouchInput { swipe(Offset(centerX, height * 0.6f), Offset(centerX, height * 0.2f), 300) }
        compose.waitUntil(10_000) { host.chrome.lastOrNull() == ScriptureViewerChromeRequest.hide }
        waitForRest(viewer())
        // back at the top by the host (no scroll by the reader), the bar still away: a pull down brings it
        host.controller.scroll(toOffset = 0.0)
        val requests = host.chrome.size
        node.performTouchInput { swipe(Offset(centerX, height * 0.3f), Offset(centerX, height * 0.8f), 400) }
        compose.waitUntil(10_000) { host.chrome.size > requests }
        assertEquals(ScriptureViewerChromeRequest.show, host.chrome.last())
    }

    /** A host that brings the bar back by itself (0.2.12, `barShowsOnScrollUp` off): scrolling up leaves it away; once the host has
     *  shown it (`barWasShown`), scrolling down sends it away again. */
    @Test
    fun withoutScrollUpTheBarStaysAwayUntilTheHostBringsIt() {
        val host = showPsalm {
            listenForChrome()
            configuration = ScriptureViewerConfiguration(barShowsOnScrollUp = false)
        }
        val view = viewer()
        val node = compose.onNodeWithTag("viewer")
        node.performTouchInput { swipe(Offset(centerX, height * 0.7f), Offset(centerX, height * 0.2f), 300) }
        compose.waitUntil(10_000) { host.chrome.isNotEmpty() }
        assertEquals(ScriptureViewerChromeRequest.hide, host.chrome.first())
        waitForRest(view)
        node.performTouchInput { swipe(Offset(centerX, height * 0.3f), Offset(centerX, height * 0.6f), 300) }
        waitForRest(view)
        Thread.sleep(300)
        assertEquals("scrolling up leaves it away", listOf(ScriptureViewerChromeRequest.hide), host.chrome.toList())
        onMain { host.controller.barWasShown() }
        node.performTouchInput { swipe(Offset(centerX, height * 0.7f), Offset(centerX, height * 0.2f), 300) }
        compose.waitUntil(10_000) { host.chrome.size == 2 }
        assertEquals(ScriptureViewerChromeRequest.hide, host.chrome.last())
    }

    @Test
    fun aNewTextSettlesTheBarAndTheFirstLeavesIt() {
        val host = Host()
        host.text = psalm
        host.listenForChrome()
        show(host)
        // the first text leaves the bar
        Thread.sleep(800)
        assertEquals(emptyList<ScriptureViewerChromeRequest>(), host.chrome)
        // a short text in its place: the bar is there
        onMain { host.text = ScriptureText(text = "Another entry.") }
        compose.waitUntil(10_000) { host.chrome.isNotEmpty() }
        assertEquals(ScriptureViewerChromeRequest.show, host.chrome.last())
        // a long one: it goes
        onMain { host.text = psalmWithMarkers }
        compose.waitUntil(10_000) { host.chrome.lastOrNull() == ScriptureViewerChromeRequest.hide }
        Thread.sleep(800)
        assertEquals(ScriptureViewerChromeRequest.hide, host.chrome.last())
    }

    @Test
    fun aSepiaPageHasItsOwnColoursAndNightModeKeepsBlack() {
        val host = showPsalm { theme = ScriptureViewerTheme(page = ScriptureViewerPage.sepia) }
        val view = viewer()
        onMain {
            assertEquals(android.graphics.Color.parseColor("#F4ECD8"), (view.background as android.graphics.drawable.ColorDrawable).color)
            assertEquals(android.graphics.Color.parseColor("#5B4636"), view.textView.currentTextColor)
        }
        onMain { host.theme = ScriptureViewerTheme(nightMode = true, page = ScriptureViewerPage.sepia) }
        compose.waitForIdle()
        onMain {
            assertEquals(android.graphics.Color.BLACK, (view.background as android.graphics.drawable.ColorDrawable).color)
            assertEquals(android.graphics.Color.WHITE, view.textView.currentTextColor)
        }
    }

    @Test
    fun theEndIsReportedOnceWhenTheReaderScrollsThere() {
        val host = showPsalm()
        // Put there by the host: the reader has not read it.
        host.controller.scroll(toVerse = 174)
        onMain { assertEquals(0, host.ends) }
        assertFalse(host.controller.isAtEnd)
        val node = compose.onNodeWithTag("viewer")
        node.performTouchInput { swipe(Offset(centerX, height * 0.7f), Offset(centerX, height * 0.2f), 200) }
        compose.waitUntil(10_000) { host.ends == 1 }
        assertTrue(host.controller.isAtEnd)
        node.performTouchInput { swipe(Offset(centerX, height * 0.4f), Offset(centerX, height * 0.6f), 200) }
        node.performTouchInput { swipe(Offset(centerX, height * 0.7f), Offset(centerX, height * 0.2f), 200) }
        Thread.sleep(800)
        onMain { assertEquals(1, host.ends) }
        // A new text is unread again.
        host.text = psalmWithMarkers
        onMain { assertFalse(host.controller.isAtEnd) }
    }

    @Test
    fun swipesPullsAndTheEndOfADragAreGestures() {
        val host = showPsalm { configuration = ScriptureViewerConfiguration(pullChangesChapter = true) }
        val node = compose.onNodeWithTag("viewer")
        node.performTouchInput { swipe(Offset(width * 0.8f, centerY), Offset(width * 0.2f, centerY + 10f), 120) }
        compose.waitUntil(10_000) { host.gestures.contains(ScriptureViewerGesture.swipeLeft) }
        node.performTouchInput { swipe(Offset(width * 0.2f, centerY), Offset(width * 0.8f, centerY - 10f), 120) }
        compose.waitUntil(10_000) { host.gestures.contains(ScriptureViewerGesture.swipeRight) }
        // An unhurried swipe is one too: what counts is how far the finger went sideways, not how fast.
        host.gestures.clear()
        node.performTouchInput { swipe(Offset(width * 0.8f, centerY), Offset(width * 0.2f, centerY + 10f), 1_200) }
        compose.waitUntil(10_000) { host.gestures.contains(ScriptureViewerGesture.swipeLeft) }
        assertEquals(listOf(ScriptureViewerGesture.swipeLeft), host.gestures.filter { it != ScriptureViewerGesture.plainTap })
        assertTrue(host.pulls.isEmpty())

        // At the top, a drag on down past it asks for the previous chapter.
        node.performTouchInput { swipe(Offset(centerX, height * 0.2f), Offset(centerX, height * 0.8f), 400) }
        compose.waitUntil(10_000) { host.pulls.isNotEmpty() }
        assertEquals(listOf(ScriptureViewerPull.previousChapter), host.pulls)

        // With the pull off and the drag's end wanted (Automatic Fullscreen), letting go is reported.
        host.configuration = ScriptureViewerConfiguration(reportsDragEnd = true)
        compose.waitForIdle()
        node.performTouchInput { swipe(Offset(centerX, height * 0.6f), Offset(centerX, height * 0.4f), 300) }
        compose.waitUntil(10_000) { host.gestures.contains(ScriptureViewerGesture.dragEnded) }
        assertEquals(1, host.pulls.size)

        // The three-finger drag's rule: once for each drag, from 100 dp.
        val view = viewer()
        onMain {
            val density = view.resources.displayMetrics.density
            view.resetThreeFingerDrag()
            view.reportThreeFingerDrag(verticalDistance = 60 * density)
            assertFalse(host.gestures.contains(ScriptureViewerGesture.threeFingerDrag))
            view.reportThreeFingerDrag(verticalDistance = -120 * density)
            view.reportThreeFingerDrag(verticalDistance = -160 * density)
            assertEquals(1, host.gestures.count { it == ScriptureViewerGesture.threeFingerDrag })
        }
    }

    // MARK: Sizing

    @Test
    fun aViewerThatDoesNotScrollTakesTheHeightOfItsText() {
        val host = Host()
        host.text = ScriptureText(text = "A note of two lines.\nThe second line.")
        host.configuration = ScriptureViewerConfiguration(topInset = 10.0, bottomInset = 6.0, scrolls = false)
        compose.setContent {
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
                ScriptureViewer(text = host.text, modifier = Modifier.fillMaxWidth().testTag("viewer"), configuration = host.configuration,
                                controller = host.controller, events = host.events)
                BasicText("below", Modifier.testTag("below"))
            }
        }
        val view = viewer()
        onMain {
            val density = view.resources.displayMetrics.density
            assertEquals(2, view.textView.layout.lineCount)
            assertEquals(view.textView.layout.height + (10 * density).roundToInt() + (6 * density).roundToInt(), view.height)
            assertTrue(view.height < compose.activity.window.decorView.height / 4)
        }
        // Text that fits has been read to its end as soon as it shows.
        compose.waitUntil(10_000) { host.ends == 1 }
    }

    // MARK: Accessibility

    @Test
    fun theTextIsReadAsTextNotAsAnEditBox() {
        showPsalm()
        val view = viewer()
        onMain {
            val node = view.textView.createAccessibilityNodeInfo()
            assertEquals("android.widget.TextView", node.className.toString())
            assertFalse(node.isEditable)
            assertTrue(node.text.toString().contains("Blessed are the undefiled"))
            val granularities = node.movementGranularities
            for (wanted in listOf(AccessibilityNodeInfo.MOVEMENT_GRANULARITY_WORD, AccessibilityNodeInfo.MOVEMENT_GRANULARITY_LINE,
                                  AccessibilityNodeInfo.MOVEMENT_GRANULARITY_PARAGRAPH)) {
                assertTrue("moves by granularity $wanted", granularities and wanted != 0)
            }
        }
    }

    // MARK: Measurements (plan D185): logged, not asserted

    @Test
    fun measuresStylingAndFirstLayout() {
        val context = compose.activity
        val metrics = context.resources.displayMetrics
        for ((name, text) in listOf("plain" to psalm, "with Strong's and morphology" to psalmWithMarkers)) {
            onMain {
                val theme = ScriptureTextTheme(ScriptureViewerTheme(), metrics.density, context.resources.configuration.fontScale)
                var styling = 0L
                var layout = 0L
                var lines = 0
                val runs = 5
                repeat(runs) {
                    val view = ScriptureTextView(context)
                    val start = System.nanoTime()
                    view.display(text, theme)
                    val styled = System.nanoTime()
                    view.measure(View.MeasureSpec.makeMeasureSpec(metrics.widthPixels, View.MeasureSpec.EXACTLY),
                                 View.MeasureSpec.makeMeasureSpec(metrics.heightPixels, View.MeasureSpec.EXACTLY))
                    view.layout(0, 0, metrics.widthPixels, metrics.heightPixels)
                    val laidOut = System.nanoTime()
                    styling += styled - start
                    layout += laidOut - styled
                    lines = view.textView.layout.lineCount
                }
                val spans = (ScriptureTextStyler.spannable(text, theme) as Spanned).let { it.getSpans(0, it.length, Any::class.java).size }
                Log.i("ScriptureViewerMeasure", "Psalm 119 $name: ${text.text.length} characters, $spans spans, $lines lines; " +
                        "styling ${styling / runs / 1_000_000.0} ms, measure and layout ${layout / runs / 1_000_000.0} ms (mean of $runs)")
                assertTrue(lines > 200)
            }
        }
        // A highlight change: the time to repaint the spans, with no layout.
        val host = showPsalm()
        val view = viewer()
        onMain {
            val start = System.nanoTime()
            view.setBookmarkHighlights(verses = (1..176).toList(), hexColours = List(176) { "#3478F6" })
            view.setSearchMarks(kotlinList(marks("thy|word")))
            val elapsed = (System.nanoTime() - start) / 1_000_000.0
            Log.i("ScriptureViewerMeasure", "176 bookmark verses and ${view.paintedHighlights.size - 176} search hits painted in $elapsed ms, layout requested: ${view.textView.isLayoutRequested}")
            assertFalse(view.textView.isLayoutRequested)
        }
        assertTrue(abs(host.controller.scrollOffset) < 1)
    }
}
