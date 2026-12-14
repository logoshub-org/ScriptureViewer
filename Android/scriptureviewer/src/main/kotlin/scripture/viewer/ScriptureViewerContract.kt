// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

package scripture.viewer

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import org.logoshub.ebiblia.EbStyleSheet
import org.logoshub.ebiblia.EbTapTarget

// The contract between a host app and a scripture viewer, the Kotlin of `Sources/ScriptureViewer/ScriptureViewerContract.swift`
// written by hand (0.7.0; until 0.6.0 Skip transpiled the Swift): the same names, values and rules, so a host written for one
// platform reads the same on the other (ScriptureViewerContract.md). The text and what a tap lands on are eBiblia's
// (`EbScriptureText`, `EbTapTarget`). The reader draws and scrolls text and reports; it opens no screen, resolves no lookup and keeps
// no preference.

/**
 * The page the text is on by day: white, sepia (a light brown) or grey. Night mode keeps its black page whatever is chosen. Each page
 * has its own text colour, and on sepia and grey the red letters, the markers and the links are a shade deeper, so that each reads at
 * least as well as it does on white. Colours are `#RRGGBB`, the same on every platform.
 */
@Suppress("EnumEntryName")   // the Swift contract's names
enum class ScriptureViewerPage(val rawValue: String) {
    white("white"),
    sepia("sepia"),
    grey("grey");

    val backgroundHex: String
        get() = when (this) {
            white -> "#FFFFFF"
            sepia -> "#F4ECD8"
            grey -> "#E6E6E6"
        }

    val textHex: String
        get() = when (this) {
            white -> "#000000"
            sepia -> "#5B4636"
            grey -> "#1C1C1E"
        }

    /** The words of Christ. */
    val redLetterHex: String get() = if (this == white) "#D03030" else "#B42828"
    /** Strong's, morphology, footnote and cross-reference markers. */
    val markerHex: String get() = if (this == white) "#808080" else "#707070"
    val linkHex: String get() = if (this == white) "#FF00FF" else "#C000C0"

    companion object {
        /** The page of a stored name; null for a name not known. */
        fun of(rawValue: String): ScriptureViewerPage? = entries.firstOrNull { it.rawValue == rawValue }
    }
}

/**
 * How the text looks. A value, not a platform theme: each platform turns it into its own fonts and colours. [fontSize] is in CSS
 * points, as the preference stores it; [isWide] the wider layout (a tablet); [styleSheet] replaces the classic rules when set;
 * [lexicalLinks] draws words that carry a Strong's number or a morphology code as links, a quiet underline in the marker colour, so the
 * reader sees they can be tapped (the text does not change).
 */
data class ScriptureViewerTheme(
    val nightMode: Boolean = false,
    val fontName: String = "Helvetica Neue",
    val fontSize: Double = 14.0,
    val isWide: Boolean = false,
    val rightToLeft: Boolean = false,
    val styleSheet: EbStyleSheet? = null,
    /** The page by day; night mode ignores it. */
    val page: ScriptureViewerPage = ScriptureViewerPage.white,
    val lexicalLinks: Boolean = false,
)

/** What is marked in the text, apart from the selection. */
data class ScriptureHighlights(
    /** A bookmark's verses, each in its folder's colour. */
    val bookmarks: List<Verse> = emptyList(),
    /**
     * What the search a result was chosen from found in this text, as the host's library gives it. The ranges are of this text as
     * presented: a text shown another way (Strong's numbers on, say) needs its own.
     */
    val searchMarks: List<Mark> = emptyList(),
) {
    data class Verse(val verse: Int, val hexColour: String)

    /** A range of the text on show, in UTF-16 offsets. One outside the text is not painted. */
    data class Mark(val start: Int, val length: Int)
}

/** An item the host adds to the selection menu (Add Bookmark, Copy verses…). The reader shows it and reports the choice. */
data class ScriptureMenuItem(val id: String, val title: String)

/** How the reader is set up. Everything has a sensible default. */
data class ScriptureViewerConfiguration(
    /** Space the host's bars cover, which the text scrolls under and keeps clear of (dp). */
    val topInset: Double = 0.0,
    val bottomInset: Double = 0.0,
    /** Scrolls itself (a chapter), or sizes to its text (a note in a pane). */
    val scrolls: Boolean = true,
    /** A pull past the top or the end asks for the previous or the next chapter. */
    val pullChangesChapter: Boolean = false,
    /** Items added to the selection menu, in order, before the system's own. */
    val menuItems: List<ScriptureMenuItem> = emptyList(),
    /** Report `dragEnded` when the reader lets go of a drag that did not pull past an end (Automatic Fullscreen goes fullscreen on it). */
    val reportsDragEnd: Boolean = false,
    /**
     * The host shows its own menu for a selection: the platform's selection menu (and [menuItems] in it) is not shown, and
     * `onSelectionMenu` is sent when it would have been.
     */
    val hostSelectionMenu: Boolean = false,
    /**
     * Scrolling up asks for the host's hidden bars back (`onChromeRequest`). Off, only a push past the end of the text or a pull at its
     * top asks; the host brings the bars back in its own way too (a grab handle) and tells the controller (`barWasShown()`).
     */
    val barShowsOnScrollUp: Boolean = true,
    /** A push past the end of the text (on a text too short to scroll, any push up) shows or hides the host's bars. */
    val barFollowsPushPastEnd: Boolean = true,
    /**
     * A pull down past the top of the text (on a text too short to scroll, any pull down) toggles the host's bars, as a push past the
     * end does. Off (the default), the pull only shows them.
     */
    val barTogglesOnPullAtTop: Boolean = false,
)

/** What the reader has selected: UTF-16 offsets into the text, and the verses they touch. */
data class ScriptureSelection(val start: Int, val length: Int, val verses: IntRange?)

/**
 * Gestures the host may give a meaning to (fullscreen, next chapter, the module list). A plain tap is one on text that is not a tap
 * target; a tap on a verse number, a word or a link is `onTap`. [dragEnded]: the reader let go of a drag (only reported when the
 * configuration asks for it).
 */
@Suppress("EnumEntryName")
enum class ScriptureViewerGesture { plainTap, twoFingerTap, swipeLeft, swipeRight, threeFingerDrag, dragEnded }

@Suppress("EnumEntryName")
enum class ScriptureViewerPull { previousChapter, nextChapter }

/**
 * The reader's wish for the host's bars: sent as the text scrolls (the rule that down hides and up shows), and on a push past the end or
 * a pull at the top. The host decides whether to obey.
 */
@Suppress("EnumEntryName")
enum class ScriptureViewerChromeRequest { show, hide }

/** What the reader reports. Every one is optional; all run on the main thread. */
class ScriptureViewerEvents {
    /** Scrolled: the offset (dp) and the verse at the top. */
    var onScroll: ((offset: Double, verse: Int) -> Unit)? = null
    /** The last of the text came into view (a reading plan counts a day as read from it). */
    var onReachedEnd: (() -> Unit)? = null
    /** A tap on a verse number, a word, a note letter or a link, with where it was and what the markup said about it. */
    var onTap: ((EbTapTarget) -> Unit)? = null
    var onGesture: ((ScriptureViewerGesture) -> Unit)? = null
    var onPull: ((ScriptureViewerPull) -> Unit)? = null
    var onChromeRequest: ((ScriptureViewerChromeRequest) -> Unit)? = null
    /** The selection changed (null: nothing is selected). */
    var onSelectionChange: ((ScriptureSelection?) -> Unit)? = null
    /** A menu item of the configuration was chosen, with the selection it was chosen on. */
    var onMenuItem: ((id: String, selection: ScriptureSelection) -> Unit)? = null
    /**
     * The platform would show its selection menu now (the reader has finished selecting), and the configuration's `hostSelectionMenu`
     * asks the host to show its own: the selection it is for. `ScriptureViewerController.frameOfSelection()` says where it is.
     */
    var onSelectionMenu: ((selection: ScriptureSelection) -> Unit)? = null
    /**
     * With `hostSelectionMenu`: the platform would put its selection menu away now, as a dragged handle moves the selection. The host's
     * menu goes until the next `onSelectionMenu`, which comes as the reader lets go.
     */
    var onSelectionMenuHide: (() -> Unit)? = null
    /**
     * Asked, not told: whether the bars may be sent away by a tap on the text. Neither viewer asks it any more (Android from 0.2.10);
     * it is kept so that hosts that set it still build.
     */
    var canHideChrome: (() -> Boolean)? = null
    /** The selection menu's Share was chosen: the text as the reader copies it. Without this the viewer shows the system's share sheet. */
    var onShare: ((text: String) -> Unit)? = null
    /** Asked, not told: the reference line put above copied text for these verses ("John 3:16–18 (KJV)"), or null for none. */
    var referenceLine: ((verses: IntRange) -> String?)? = null
}

/** The platform view implements this; the controller forwards to it. */
interface ScriptureViewerDriver {
    fun scroll(toVerse: Int, animated: Boolean)
    fun scroll(toOffset: Double, animated: Boolean)
    /**
     * Keeps the character at a UTF-16 offset of the text in view, above `coveredBelow` dp at the foot of the view that the host is about
     * to cover (a pane rising over or under the text): scrolls only as far as that needs, and not at all when it already shows.
     */
    fun reveal(textOffset: Int, coveredBelow: Double, animated: Boolean) {}
    fun focus(verse: Int)
    fun clearFocus()
    fun clearSelection()
    /** The host brought its bars back by itself: the scroll rule starts again from here, so scrolling down hides them again. */
    fun barWasShown()
    /** The host sent its bars away by itself: the scroll rule counts them as hidden, so a push or a pull brings them back. */
    fun barWasHidden()
}

/**
 * What the host holds on to: commands for the reader, and what the reader last said, observable by the host's composables.
 *
 * A view applies a new text a moment after the host sets it (Compose updates its views on its next turn), so commands the host sends in
 * between would act on the old text. The host says [willShowNewText] when it changes the text or the theme; commands are then held until
 * the view says [textWasShown], and run in order. Used on the main thread.
 */
@Stable
class ScriptureViewerController {
    var currentVerse: Int by mutableStateOf(0)
        private set
    var scrollOffset: Double by mutableStateOf(0.0)
        private set
    var selection: ScriptureSelection? by mutableStateOf(null)
        private set
    var focusedVerse: Int? by mutableStateOf(null)
        private set
    var isAtEnd: Boolean by mutableStateOf(false)
        private set

    /** Set by the platform view when it shows the text, and cleared when it goes. */
    var driver: ScriptureViewerDriver? = null

    private var awaitingText = false
    private val held = ArrayList<(ScriptureViewerDriver) -> Unit>()

    fun scroll(toVerse: Int, animated: Boolean = false) = send { it.scroll(toVerse = toVerse, animated = animated) }
    fun scroll(toOffset: Double, animated: Boolean = false) = send { it.scroll(toOffset = toOffset, animated = animated) }

    /**
     * Keeps a spot of the text in view when the host is about to cover the foot of the viewer: the character at [textOffset] (a tap's
     * `EbTapContext.offset`) stays above the [coveredBelow] dp the host's pane will take. Nothing moves when it already would.
     */
    fun reveal(textOffset: Int, coveredBelow: Double = 0.0, animated: Boolean = true) =
        send { it.reveal(textOffset, coveredBelow, animated) }

    fun focus(verse: Int) {
        focusedVerse = verse
        send { it.focus(verse) }
    }

    fun clearFocus() {
        focusedVerse = null
        send { it.clearFocus() }
    }

    fun clearSelection() = send { it.clearSelection() }

    /**
     * The host brought its bars back by itself (a grab handle): the viewer counts them as shown, so scrolling down sends them away again
     * and a push past the end hides them. Sent at once, not held for a new text (a new text settles the bars anyway).
     */
    fun barWasShown() {
        driver?.barWasShown()
    }

    /**
     * The host sent its bars away by itself (the book navigator opened): the viewer counts them as hidden, so the next push past the end
     * or pull at the top brings them back. Sent at once, as [barWasShown].
     */
    fun barWasHidden() {
        driver?.barWasHidden()
    }

    private fun send(command: (ScriptureViewerDriver) -> Unit) {
        if (awaitingText) {
            held.add(command)
        } else {
            driver?.let(command)
        }
    }

    /** The host is about to change the text or the theme: hold commands until it is on show. Commands held for an earlier text are dropped. */
    fun willShowNewText() {
        awaitingText = true
        held.clear()
        focusedVerse = null
    }

    /** The platform view has put the text on show: run what was held. */
    fun textWasShown() {
        if (!awaitingText) return
        awaitingText = false
        val commands = held.toList()
        held.clear()
        val driver = driver ?: return
        for (command in commands) command(driver)
    }

    // The platform view reports through these.

    fun update(scrollOffset: Double, verse: Int, atEnd: Boolean) {
        this.scrollOffset = scrollOffset
        currentVerse = verse
        isAtEnd = atEnd
    }

    fun update(selection: ScriptureSelection?) {
        this.selection = selection
    }
}
