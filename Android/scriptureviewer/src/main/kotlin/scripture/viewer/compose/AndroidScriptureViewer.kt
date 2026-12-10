// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

package scripture.viewer.compose

import android.graphics.Rect
import android.view.ViewGroup
import androidx.compose.runtime.Composable
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.Modifier
import androidx.compose.ui.viewinterop.AndroidView
import scripture.text.ScriptureHighlights
import scripture.text.ScriptureText
import scripture.text.ScriptureViewerChromeRequest
import scripture.text.ScriptureViewerConfiguration
import scripture.text.ScriptureViewerController
import scripture.text.ScriptureViewerDriver
import scripture.text.ScriptureViewerEvents
import scripture.text.ScriptureViewerTheme

/**
 * The scripture viewer, as a composable (plan D157 and D185, ScriptureViewerContract.md): the Android realisation of the contract.
 * It takes the text and the values of the contract and reports through its events; a `TextView` holding the chapter as one
 * `Spannable` ([ScriptureTextView]) does the drawing underneath. It opens no screen, resolves no lookup and reads no preference:
 * the host does.
 *
 * ```
 * ScriptureViewer(text = chapter, theme = theme, highlights = marks, configuration = setup, controller = controller, events = events)
 * ```
 *
 * A viewer that scrolls fills the space it is given; one that does not (`configuration.scrolls = false`) takes the height its text
 * needs at the width it is offered, plus its insets.
 */
@Composable
fun ScriptureViewer(
    text: ScriptureText,
    modifier: Modifier = Modifier,
    theme: ScriptureViewerTheme = ScriptureViewerTheme(),
    highlights: ScriptureHighlights = ScriptureHighlights(),
    configuration: ScriptureViewerConfiguration = ScriptureViewerConfiguration(),
    controller: ScriptureViewerController? = null,
    events: ScriptureViewerEvents = ScriptureViewerEvents(),
) {
    AndroidView(
        factory = { context -> ScriptureTextView(context).also { it.tag = ScriptureViewerBridge(it) } },
        modifier = modifier,
        update = { view ->
            // The bridge reads and writes the controller's observable state; none of that is a reason to run this block again.
            Snapshot.withoutReadObservation {
                (view.tag as ScriptureViewerBridge).apply(text, theme, highlights, configuration, controller, events)
            }
        },
        onRelease = { view -> (view.tag as ScriptureViewerBridge).release() },
    )
}

/**
 * Where a verse's first line is on screen, in the window's coordinates and in pixels, for a menu that comes from the verse. Null
 * before the viewer has shown the text, or when the text has no such verse.
 */
fun ScriptureViewerController.frameOfVerse(verse: Int): Rect? = (driver as? ScriptureViewerBridge)?.view?.frameOfVerse(verse)

/** Where the selection is on screen, in the window's coordinates and in pixels, for the host's own menu (`hostSelectionMenu`, 0.2.11, as
 *  iOS's `frameOfSelection()`). Null when nothing is selected. */
fun ScriptureViewerController.frameOfSelection(): Rect? = (driver as? ScriptureViewerBridge)?.view?.frameOfSelection()

/** Turns the text view's reports into the contract's events, and the controller's commands into the text view's calls. */
internal class ScriptureViewerBridge(val view: ScriptureTextView) : ScriptureViewerDriver {

    private var events = ScriptureViewerEvents()
    private var controller: ScriptureViewerController? = null
    private var shown: Shown? = null
    private var painted: ScriptureHighlights? = null
    private var insets: Pair<Double, Double>? = null

    /** What the text on show was styled from: a change of any of them styles it again. */
    private class Shown(val text: ScriptureText, val theme: ScriptureViewerTheme, val density: Float, val fontScale: Float) {
        fun matches(text: ScriptureText, theme: ScriptureViewerTheme, density: Float, fontScale: Float): Boolean =
            this.density == density && this.fontScale == fontScale && this.theme == theme && (this.text === text || this.text == text)
    }

    init {
        view.onTap = { target -> events.onTap?.invoke(target) }
        view.onSelectionChange = { start, length ->
            val selection = view.selection(start, length)
            controller?.update(selection = selection)
            events.onSelectionChange?.invoke(selection)
        }
        view.onMenuItem = { id, start, length -> view.selection(start, length)?.let { selection -> events.onMenuItem?.invoke(id, selection) } }
        view.onSelectionMenu = { start, length -> view.selection(start, length)?.let { selection -> events.onSelectionMenu?.invoke(selection) } }
        view.onSelectionMenuHide = { events.onSelectionMenuHide?.invoke() }
        view.copyReference = { first, last -> if (first <= last) events.referenceLine?.invoke(first..last) else null }
        view.onScrolled = { offset ->
            controller?.let { it.update(scrollOffset = offset, verse = view.currentVerse, atEnd = it.isAtEnd) }
            events.onScroll?.invoke(offset, view.currentVerse)
        }
        view.onReachedEnd = {
            controller?.let { it.update(scrollOffset = it.scrollOffset, verse = view.currentVerse, atEnd = true) }
            events.onReachedEnd?.invoke()
        }
        view.onGesture = { gesture -> events.onGesture?.invoke(gesture) }
        view.onPull = { pull -> events.onPull?.invoke(pull) }
    }

    fun apply(text: ScriptureText, theme: ScriptureViewerTheme, highlights: ScriptureHighlights, configuration: ScriptureViewerConfiguration,
              controller: ScriptureViewerController?, events: ScriptureViewerEvents) {
        this.events = events
        if (this.controller !== controller) {
            release()
            this.controller = controller
        }
        if (controller != null && controller.driver !== this) controller.driver = this

        view.pullChangesChapter = configuration.pullChangesChapter
        view.menuItems = kotlinList(configuration.menuItems)
        view.hostSelectionMenu = configuration.hostSelectionMenu
        view.reportsDragEnd = configuration.reportsDragEnd
        view.barShowsOnScrollUp = configuration.barShowsOnScrollUp
        view.barFollowsPushPastEnd = configuration.barFollowsPushPastEnd
        view.barTogglesOnPullAtTop = configuration.barTogglesOnPullAtTop
        view.onChromeRequest = events.onChromeRequest?.let { request ->
            { hide -> request(if (hide) ScriptureViewerChromeRequest.hide else ScriptureViewerChromeRequest.show) }
        }
        view.canHideChrome = events.canHideChrome
        view.onShare = events.onShare
        if (insets?.first != configuration.topInset || insets?.second != configuration.bottomInset) {
            insets = Pair(configuration.topInset, configuration.bottomInset)
            view.setInsets(top = configuration.topInset, bottom = configuration.bottomInset)
        }
        view.scrolls = configuration.scrolls
        // What the composable is measured by: all the height it is offered, or the height of its text.
        val height = if (configuration.scrolls) ViewGroup.LayoutParams.MATCH_PARENT else ViewGroup.LayoutParams.WRAP_CONTENT
        if (view.layoutParams?.height != height) view.layoutParams = ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, height)

        val metrics = view.resources.displayMetrics
        val fontScale = view.resources.configuration.fontScale
        var shownNow = false
        val previous = shown
        if (previous?.matches(text, theme, metrics.density, fontScale) != true) {
            shown = Shown(text, theme, metrics.density, fontScale)
            painted = null
            val styled = ScriptureTextTheme(theme, metrics.density, fontScale)
            if (previous != null && (previous.text === text || previous.text == text)) {
                // The same text in another theme keeps the reader's place; the view reports it once the new styling is laid out.
                view.restyle(styled)
            } else {
                view.display(text, styled)
                // A new text starts at its top, unread.
                controller?.update(scrollOffset = 0.0, verse = view.currentVerse, atEnd = false)
            }
            shownNow = true
        }
        if (painted != highlights) {
            painted = highlights
            paint(highlights)
        }
        if (shownNow) controller?.textWasShown()
    }

    private fun paint(highlights: ScriptureHighlights) {
        val bookmarks = kotlinList(highlights.bookmarks)
        view.setBookmarkHighlights(verses = bookmarks.map { it.verse }, hexColours = bookmarks.map { it.hexColour })
        view.highlightSearchTerms(kotlinList(highlights.searchTerms))
        highlights.strongs?.let { view.highlightStrongs(it) }
    }

    /** The view is going away, or has been given another controller: the old one no longer drives it. */
    fun release() {
        controller?.let { if (it.driver === this) it.driver = null }
    }

    // MARK: ScriptureViewerDriver

    override fun scroll(toVerse: Int, animated: Boolean) = view.scrollToVerse(toVerse, animated)
    override fun scroll(toOffset: Double, animated: Boolean) = view.scrollToOffset(toOffset, animated)
    override fun reveal(textOffset: Int, coveredBelow: Double, animated: Boolean) = view.reveal(textOffset, coveredBelow, animated)
    override fun focus(verse: Int) = view.focusVerse(verse)
    override fun clearFocus() = view.clearVerseFocus()
    override fun clearSelection() = view.clearSelection()
    override fun barWasShown() = view.barWasShown()
    override fun barWasHidden() = view.barWasHidden()
}
