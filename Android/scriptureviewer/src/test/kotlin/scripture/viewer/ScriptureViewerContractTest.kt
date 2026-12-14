// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

package scripture.viewer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.assertFalse
import org.junit.Test

/** The controller and the values of the contract, case for case the Swift's (`Tests/ScriptureViewerContractTests`). */
class ScriptureViewerContractTest {

    private class RecordingDriver : ScriptureViewerDriver {
        val calls = ArrayList<String>()
        override fun scroll(toVerse: Int, animated: Boolean) { calls.add("verse $toVerse $animated") }
        override fun scroll(toOffset: Double, animated: Boolean) { calls.add("offset $toOffset $animated") }
        override fun reveal(textOffset: Int, coveredBelow: Double, animated: Boolean) { calls.add("reveal $textOffset $coveredBelow $animated") }
        override fun focus(verse: Int) { calls.add("focus $verse") }
        override fun clearFocus() { calls.add("clearFocus") }
        override fun clearSelection() { calls.add("clearSelection") }
        override fun barWasShown() { calls.add("barWasShown") }
        override fun barWasHidden() { calls.add("barWasHidden") }
    }

    @Test
    fun theControllerForwardsItsCommandsToThePlatformView() {
        val controller = ScriptureViewerController()
        val driver = RecordingDriver()
        controller.driver = driver
        controller.scroll(toVerse = 105)
        controller.scroll(toOffset = 120.5, animated = true)
        controller.reveal(textOffset = 812, coveredBelow = 240.0)
        controller.focus(verse = 16)
        controller.clearFocus()
        controller.clearSelection()
        assertEquals(listOf("verse 105 false", "offset 120.5 true", "reveal 812 240.0 true", "focus 16", "clearFocus", "clearSelection"),
                     driver.calls)
    }

    /** A driver that does not implement `reveal` (a host's test double) still builds, and ignores it. */
    @Test
    fun aDriverWithoutRevealIgnoresIt() {
        val calls = ArrayList<String>()
        val driver = object : ScriptureViewerDriver {
            override fun scroll(toVerse: Int, animated: Boolean) { calls.add("verse $toVerse") }
            override fun scroll(toOffset: Double, animated: Boolean) {}
            override fun focus(verse: Int) {}
            override fun clearFocus() {}
            override fun clearSelection() {}
            override fun barWasShown() {}
            override fun barWasHidden() {}
        }
        val controller = ScriptureViewerController()
        controller.driver = driver
        controller.reveal(textOffset = 3)
        controller.scroll(toVerse = 2)
        assertEquals(listOf("verse 2"), calls)
    }

    /** The host's own way of bringing the bars back reaches the view at once, even while a new text is awaited. */
    @Test
    fun theHostShowingTheBarsReachesThePlatformViewAtOnce() {
        val controller = ScriptureViewerController()
        val driver = RecordingDriver()
        controller.driver = driver
        controller.willShowNewText()
        controller.barWasShown()
        controller.barWasHidden()
        assertEquals(listOf("barWasShown", "barWasHidden"), driver.calls)
        assertTrue("scrolling up still shows the bars unless the host asks otherwise", ScriptureViewerConfiguration().barShowsOnScrollUp)
    }

    @Test
    fun theControllerKeepsWhatThePlatformViewLastSaid() {
        val controller = ScriptureViewerController()
        controller.update(scrollOffset = 16908.0, verse = 105, atEnd = false)
        controller.update(selection = ScriptureSelection(start = 751, length = 189, verses = 11..14))
        assertEquals(105, controller.currentVerse)
        assertEquals(16908.0, controller.scrollOffset, 0.0)
        assertEquals(11..14, controller.selection?.verses)
        controller.focus(verse = 7)
        assertEquals(7, controller.focusedVerse)
        controller.clearFocus()
        assertNull(controller.focusedVerse)
    }

    @Test
    fun commandsAfterNewTextWaitUntilItIsShownAndRunInOrder() {
        val controller = ScriptureViewerController()
        val driver = RecordingDriver()
        controller.driver = driver
        controller.willShowNewText()
        controller.scroll(toVerse = 30)
        controller.focus(verse = 31)
        controller.scroll(toOffset = 400.0)
        assertTrue(driver.calls.isEmpty())
        assertEquals("what the host asked for is visible at once", 31, controller.focusedVerse)
        controller.textWasShown()
        assertEquals(listOf("verse 30 false", "focus 31", "offset 400.0 false"), driver.calls)
        controller.scroll(toVerse = 2)
        assertEquals("once shown, commands go straight through", "verse 2 false", driver.calls.last())
        controller.textWasShown()   // no effect without a pending text
        assertEquals(4, driver.calls.size)
    }

    @Test
    fun aNewerTextDropsCommandsHeldForTheOlderOne() {
        val controller = ScriptureViewerController()
        val driver = RecordingDriver()
        controller.driver = driver
        controller.willShowNewText()
        controller.scroll(toVerse = 9)
        controller.willShowNewText()
        controller.scroll(toVerse = 4)
        controller.textWasShown()
        assertEquals(listOf("verse 4 false"), driver.calls)
    }

    @Test
    fun commandsHeldBeforeTheViewExistsRunWhenItShowsTheText() {
        val controller = ScriptureViewerController()
        controller.willShowNewText()
        controller.scroll(toVerse = 12)
        val driver = RecordingDriver()
        controller.driver = driver
        controller.textWasShown()
        assertEquals(listOf("verse 12 false"), driver.calls)
    }

    @Test
    fun nothingHappensWithoutAPlatformView() {
        val controller = ScriptureViewerController()
        controller.scroll(toVerse = 3)   // no driver: no crash, no effect
        assertEquals(0, controller.currentVerse)
    }

    @Test
    fun theHostNamesTheVersesOfCopiedText() {
        val events = ScriptureViewerEvents()
        assertNull(events.referenceLine)
        events.referenceLine = { verses -> "Psalms 119:${verses.first}–${verses.last} (KJV)" }
        assertEquals("Psalms 119:9–16 (KJV)", events.referenceLine?.invoke(9..16))
    }

    @Test
    fun theDefaultsAreTheQuietOnes() {
        val configuration = ScriptureViewerConfiguration()
        assertTrue(configuration.scrolls)
        assertFalse(configuration.pullChangesChapter)
        assertTrue(configuration.menuItems.isEmpty())
        assertEquals(ScriptureHighlights(bookmarks = emptyList(), searchMarks = emptyList()), ScriptureHighlights())
        assertEquals(14.0, ScriptureViewerTheme().fontSize, 0.0)
    }

    /** The pages' colours are the Swift's, so both platforms draw the same page. */
    @Test
    fun thePagesAreTheSwiftOnes() {
        assertEquals(listOf("white", "sepia", "grey"), ScriptureViewerPage.entries.map { it.rawValue })
        assertEquals("#F4ECD8", ScriptureViewerPage.sepia.backgroundHex)
        assertEquals("#5B4636", ScriptureViewerPage.sepia.textHex)
        assertEquals("#D03030", ScriptureViewerPage.white.redLetterHex)
        assertEquals("#707070", ScriptureViewerPage.grey.markerHex)
        assertEquals("#C000C0", ScriptureViewerPage.sepia.linkHex)
        assertEquals(ScriptureViewerPage.grey, ScriptureViewerPage.of("grey"))
        assertNull(ScriptureViewerPage.of("blue"))
    }
}
