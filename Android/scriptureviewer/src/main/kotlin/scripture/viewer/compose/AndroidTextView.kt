// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

package scripture.viewer.compose

import android.annotation.SuppressLint
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import android.text.Layout
import android.text.Selection
import android.text.Spannable
import android.text.Spanned
import android.text.TextDirectionHeuristic
import android.text.TextDirectionHeuristics
import android.util.TypedValue
import android.view.ActionMode
import android.view.GestureDetector
import android.view.Menu
import android.view.MenuItem
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.FrameLayout
import android.widget.TextView
import androidx.core.widget.NestedScrollView
import scripture.text.Highlight
import scripture.text.HighlightStyle
import scripture.text.ScriptureBarScrollRule
import scripture.text.ScriptureMenuItem
import scripture.text.ScriptureSelection
import scripture.text.ScriptureText
import scripture.text.ScriptureViewerGesture
import scripture.text.ScriptureViewerPull
import scripture.text.TapKind
import scripture.text.TapTarget
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * The native reading surface on Android (plan D185): a selectable `TextView` holding the chapter as one `Spannable`, in a scroll
 * view. It scrolls to an exact verse, knows the verse at the top, dims all but a focused verse, paints highlights without a new
 * layout, finds the tap target under a finger, copies the selection as the reader's copy and reports the reader's gestures. The
 * counterpart of the iOS `ScriptureTextView`; the Compose `ScriptureViewer` sits on top of it and speaks the contract.
 *
 * Offsets it reports and takes are in density-independent units (dp), measured from the top of the text, as the iOS view's are in
 * points. It opens no screen and reads no preference: everything it is told comes through the properties below.
 */
@SuppressLint("ViewConstructor")
internal class ScriptureTextView(context: Context) : FrameLayout(context) {

    // What the host listens to (the Compose viewer turns these into the contract's events).

    /** A tap on something interactive: a marker, a link, a verse number, a word with lexical data. */
    var onTap: ((TapTarget) -> Unit)? = null
    /** The selection changed: its start and length in UTF-16 units (length 0: nothing is selected). */
    var onSelectionChange: ((Int, Int) -> Unit)? = null
    /** Items the host adds to the selection menu, and the choice of one with the selection it was chosen on. */
    var menuItems: List<ScriptureMenuItem> = emptyList()
    var onMenuItem: ((String, Int, Int) -> Unit)? = null
    /** The host shows its own menu for a selection (0.2.11, as iOS since 0.2.7): the platform's stays empty, and [onSelectionMenu] says
     *  when it would have shown, with the selection's start and length in UTF-16 units. */
    var hostSelectionMenu = false
    var onSelectionMenu: ((Int, Int) -> Unit)? = null
    /** The host's menu is to go: a dragged handle is moving the selection (0.3.3); [onSelectionMenu] comes again as it is let go. */
    var onSelectionMenuHide: (() -> Unit)? = null
    /** The scroll rule's wish for the host's bars (true: hide). When set, the view follows the rule; the host decides. */
    var onChromeRequest: ((Boolean) -> Unit)? = null
    /** No longer asked (0.2.10: a tap leaves the bars); kept so hosts that set it still build. */
    var canHideChrome: (() -> Boolean)? = null
    /** The selection menu's Share; without it, the system's share sheet. */
    var onShare: ((String) -> Unit)? = null
    /** The reference line for copied text, given its first and last verse ("John 3:16–18 (KJV)"). */
    var copyReference: ((Int, Int) -> String?)? = null
    /** The text moved: the new offset in dp. `currentVerse` is already up to date. */
    var onScrolled: ((Double) -> Unit)? = null
    /** The end of the text came into view; once for each text shown. */
    var onReachedEnd: (() -> Unit)? = null
    var onGesture: ((ScriptureViewerGesture) -> Unit)? = null
    var onPull: ((ScriptureViewerPull) -> Unit)? = null

    /** A pull past the top or the end asks for the previous or the next chapter. */
    var pullChangesChapter = false
    /** Report `dragEnded` when the reader lets go of a drag that was not a pull (Automatic Fullscreen). */
    var reportsDragEnd = false
    /** Scrolls itself (a chapter), or takes the height of its text (a note in a pane). */
    var scrolls = true
        set(value) {
            if (field == value) return
            field = value
            scroll.scrollingEnabled = value
            scroll.isNestedScrollingEnabled = value
            scroll.layoutParams = LayoutParams(MATCH_PARENT, if (value) MATCH_PARENT else WRAP_CONTENT)
        }

    /** The verse at the top of the visible area; starts at 1 for each text. */
    var currentVerse = 1
        private set
    /** The verse brought into view by navigation and shown at full strength, the rest dimmed, until the reader scrolls. */
    var focusedVerse: Int? = null
        private set

    internal val scroll = ReaderScrollView(context)
    internal val textView = ReaderTextView(context)

    private val density = resources.displayMetrics.density
    private var scripture: ScriptureText? = null
    private var theme: ScriptureTextTheme? = null
    private var metricsSpan: ParagraphMetricsSpan? = null
    private var barScrollRule = ScriptureBarScrollRule()
    /** Whether a push past the end shows or hides the bar (`ScriptureViewerConfiguration.barFollowsPushPastEnd`, 0.2.12). */
    var barFollowsPushPastEnd = true
    /** Whether a pull at the top toggles the bar, or only shows it (`ScriptureViewerConfiguration.barTogglesOnPullAtTop`, 0.2.13). */
    var barTogglesOnPullAtTop = false
    /** Whether scrolling up brings the bar back (`ScriptureViewerConfiguration.barShowsOnScrollUp`, 0.2.12). */
    var barShowsOnScrollUp: Boolean
        get() = barScrollRule.showsOnScrollUp
        set(value) { barScrollRule.showsOnScrollUp = value }

    /** The host brought its bar back by itself (0.2.12): the rule counts it as shown from where the text is. */
    fun barWasShown() {
        if (barScrollRule.hidden) barScrollRule.reset(at = scrollOffset)
    }

    /** The host sent its bar away by itself (0.2.13): the rule counts it as hidden from where the text is. */
    fun barWasHidden() {
        if (!barScrollRule.hidden) barScrollRule.forceHidden(at = scrollOffset)
    }
    private var lastReportedOffset = 0.0
    private var lastLayoutWidth = 0
    /** Commands that need the text laid out (a scroll to a verse sent in the same breath as the text), run after the next layout. */
    private val afterLayout = ArrayList<() -> Unit>()
    private var actionMode: ActionMode? = null

    init {
        textView.setTextIsSelectable(true)
        textView.includeFontPadding = false
        textView.breakStrategy = Layout.BREAK_STRATEGY_SIMPLE
        textView.hyphenationFrequency = Layout.HYPHENATION_FREQUENCY_NONE
        // The text view shows the very Spannable it is given, so highlights are added to and taken from the text on show.
        textView.setSpannableFactory(object : Spannable.Factory() {
            override fun newSpannable(source: CharSequence): Spannable = source as? Spannable ?: super.newSpannable(source)
        })
        textView.customSelectionActionModeCallback = SelectionMenu()
        textView.onSelection = { start, end -> selectionChanged(start, end - start) }
        textView.copyText = { copiedSelection() }
        textView.afterCopy = { actionMode?.finish() }
        textView.share = { text -> shareSelection(text) }

        scroll.clipToPadding = false
        scroll.isSaveEnabled = false
        scroll.addView(textView, LayoutParams(MATCH_PARENT, WRAP_CONTENT))
        scroll.onScroll = { scrolled() }
        // The scroll view follows the cursor only while text is selected (a handle dragged to an edge); otherwise a
        // selectable text view in a scroll view jumps to its cursor whenever it is laid out.
        scroll.followsCursor = { textView.hasSelection() }
        addView(scroll, LayoutParams(MATCH_PARENT, MATCH_PARENT))
    }

    // MARK: Content

    /** The text on show (tests, and hosts that need to know what the screen holds). */
    val displayedText: String get() = scripture?.text ?: ""

    fun display(scripture: ScriptureText, theme: ScriptureTextTheme) {
        // The first text a view shows (the app opening, a tab first shown) leaves the bar as it is: the reader is finding their way. An
        // empty text (a host's placeholder while it reads the first) is not a text on show.
        val replacing = this.scripture?.text?.isNotEmpty() == true
        this.scripture = scripture
        style(theme)

        currentVerse = 1
        lastReportedOffset = 0.0
        reportedEnd = false
        // A new chapter starts at its top.
        scrollTo(y = 0, animated = false)
        // Text that fits the screen has been read to its end as soon as it shows.
        whenLaidOut { post { reportEndIfAtBottom(userDriven = false) } }
        // The host's bar is settled for the new text once it is laid out, and looked at again shortly after, as on iOS (0.2.10).
        barSettlesForNewText = replacing
        val generation = ++barSettleGeneration
        whenLaidOut {
            for (delay in barSettleDelays) postDelayed({
                if (generation == barSettleGeneration) settleBarForNewText(last = delay == barSettleDelays.last())
            }, delay)
        }
    }

    /** A new text is on show and the reader has not dragged it yet: the host's bar is still to follow it. */
    private var barSettlesForNewText = false
    /** Counts the texts shown, so a look meant for one text does nothing to the next. */
    private var barSettleGeneration = 0

    /**
     * The host's bar for a new text that replaces one on show (0.2.10, as iOS's 0.2.9; a chapter, a verse chosen, a devotional's day):
     * away for a text longer than the view, so the reading starts with the whole screen; there for a text that fits, which is read at
     * a glance and left for something else. Looked at again as the text settles, until the reader drags it (the scroll rule then has
     * it) or the last look.
     */
    internal fun settleBarForNewText(last: Boolean) {
        if (!barSettlesForNewText || !scrolls) return
        val request = onChromeRequest ?: return
        val fits = textFitsView ?: return
        if (fits) barScrollRule.reset(at = scrollOffset) else barScrollRule.forceHidden(at = scrollOffset)
        request(!fits)
        if (last) barSettlesForNewText = false
    }

    /** Whether the whole text fits the visible area; null before the view and its text have a size. */
    private val textFitsView: Boolean?
        get() = if (scripture == null || scroll.height <= 0 || textView.height <= 0 || textView.layout == null) null
                else scroll.maxScroll <= density

    /**
     * The text on show in another theme (night mode, a font, a size): styled again where the reader is, not from its top. The verse at
     * the top stays at the top, the very top (heading and all) stays the very top, and an end once reached stays reached. The focus,
     * the selection and the highlights go, as for a new text; the host paints its highlights again.
     */
    fun restyle(theme: ScriptureTextTheme) {
        if (scripture == null) return
        val atTop = scroll.scrollY <= density
        val verse = currentVerse
        style(theme)
        whenLaidOut {
            if (atTop) scrollTo(y = 0, animated = false) else verseTop(verse)?.let { scrollTo(y = it, animated = false) }
            currentVerse = verse
            reportScroll()
        }
    }

    /** Styles the text on show in a theme's fonts and colours, with nothing marked until the host says so. The scroll is the caller's. */
    private fun style(theme: ScriptureTextTheme) {
        val scripture = scripture ?: return
        this.theme = theme
        bookmarkHighlights = emptyList()
        searchHighlights = emptyList()
        paintedSpans.clear()
        paintedHighlights = emptyList()
        focusedVerse = null
        dimSpans.clear()
        afterLayout.clear()
        actionMode?.finish()

        val styled = ScriptureTextStyler.spannable(scripture, theme)
        metricsSpan = styled.getSpans(0, styled.length, ParagraphMetricsSpan::class.java).firstOrNull()
        textView.typeface = theme.typeface
        textView.setTextSize(TypedValue.COMPLEX_UNIT_PX, theme.bodyPx)
        textView.setTextColor(theme.textColor)
        // The module's direction, not the first strong letter: Psalm 119's "א ALEPH." would otherwise make its paragraph
        // right-to-left in a left-to-right Bible. Said twice: the view's text direction only counts in an app that declares
        // `supportsRtl`, and the heuristic is what the layout asks for (Android 10 and later).
        textView.paragraphDirection = if (theme.rightToLeft) TextDirectionHeuristics.RTL else TextDirectionHeuristics.LTR
        textView.textDirection = if (theme.rightToLeft) View.TEXT_DIRECTION_RTL else View.TEXT_DIRECTION_LTR
        val margin = (ScriptureTextTheme.sideMarginDp(theme.isWide) * density).roundToInt()
        textView.setPadding(margin, 0, margin, 0)
        setBackgroundColor(theme.backgroundColor)
        textView.setText(styled, TextView.BufferType.SPANNABLE)
    }

    // MARK: Insets

    /** Space the host's bars cover, in dp: the text scrolls under them and rests clear of them. */
    fun setInsets(top: Double, bottom: Double) {
        scroll.setPadding(0, (top * density).roundToInt(), 0, (bottom * density).roundToInt())
    }

    // MARK: Layout

    private val isTextLaidOut: Boolean
        get() = scripture != null && width > 0 && textView.layout != null && !textView.isLayoutRequested

    /** Runs `action` now when the text is laid out, otherwise after the layout that is on its way. */
    private fun whenLaidOut(action: () -> Unit) {
        if (isTextLaidOut) action() else afterLayout.add(action)
    }

    override fun onLayout(changed: Boolean, left: Int, top: Int, right: Int, bottom: Int) {
        super.onLayout(changed, left, top, right, bottom)
        if (width != lastLayoutWidth) {
            val hadLaidOut = lastLayoutWidth != 0
            lastLayoutWidth = width
            // A new width wraps the text again. At the very top, stay there: verse 1's first line lies below any chapter or psalm
            // heading, so re-anchoring to verse 1 would scroll the heading away. Otherwise keep the verse that was at the top.
            if (hadLaidOut && scripture != null && textView.layout != null) {
                if (scroll.scrollY <= density) scrollTo(y = 0, animated = false) else verseTop(currentVerse)?.let { scrollTo(y = it, animated = false) }
            }
        }
        if (afterLayout.isNotEmpty() && scripture != null && textView.layout != null) {
            val actions = ArrayList(afterLayout)
            afterLayout.clear()
            for (action in actions) action()
        }
    }

    // MARK: Verse geometry

    /** The top of a verse's first line, in pixels from the top of the text, or null when the text has no such verse. */
    internal fun verseTop(verse: Int): Int? {
        val scripture = scripture ?: return null
        val layout = textView.layout ?: return null
        // A verse of a bridge scrolls to the bridge.
        val range = scripture.verseRange(containing = verse) ?: return null
        val line = layout.getLineForOffset(range.start.coerceIn(0, layout.text.length))
        return textView.totalPaddingTop + layout.getLineTop(line) + (metricsSpan?.spaceAbove(layout.getLineStart(line)) ?: 0)
    }

    /** Where the selection is, in the window's coordinates (for the host's own menu, 0.2.11): from the left of its first character to the
     *  right of the text, from the top of its first line to the bottom of its last; null when nothing is selected. */
    fun frameOfSelection(): Rect? {
        val layout = textView.layout ?: return null
        val (start, length) = selectedRange
        if (length <= 0) return null
        val end = (start + length).coerceAtMost(layout.text.length)
        val first = layout.getLineForOffset(start)
        val last = layout.getLineForOffset(max(end - 1, start))
        val origin = IntArray(2)
        textView.getLocationInWindow(origin)
        val left = origin[0] + textView.totalPaddingLeft
        val top = origin[1] + textView.totalPaddingTop
        val x = if (first == last) min(layout.getPrimaryHorizontal(start), layout.getPrimaryHorizontal(end)) else layout.getLineLeft(first)
        val right = if (first == last) max(layout.getPrimaryHorizontal(start), layout.getPrimaryHorizontal(end)) else layout.width.toFloat()
        return Rect(left + x.toInt(), top + layout.getLineTop(first), left + right.toInt(), top + layout.getLineBottom(last))
    }

    /** Where a verse's first line is, in the window's coordinates (for a menu that comes from the verse), or null. */
    fun frameOfVerse(verse: Int): Rect? {
        val scripture = scripture ?: return null
        val layout = textView.layout ?: return null
        val range = scripture.verseRange(containing = verse) ?: return null
        val line = layout.getLineForOffset(range.start.coerceIn(0, layout.text.length))
        val origin = IntArray(2)
        textView.getLocationInWindow(origin)
        val left = origin[0] + textView.totalPaddingLeft
        val top = origin[1] + textView.totalPaddingTop
        return Rect(left + layout.getLineLeft(line).toInt(), top + layout.getLineTop(line),
                    left + layout.getLineRight(line).toInt(), top + layout.getLineBottom(line))
    }

    /**
     * The verse at the top of the visible area: the first verse that begins on the top line, or, when none begins there, the verse
     * the line is part of. So the verse a scroll went to is the verse reported, and scrolling to the verse reported moves nothing.
     */
    internal fun verseAtTop(): Int {
        val scripture = scripture ?: return 1
        val layout = textView.layout ?: return 1
        if (scripture.verses.isEmpty) return 1
        val line = layout.getLineForVertical(max(scroll.scrollY - textView.totalPaddingTop, 0))
        val lineStart = layout.getLineStart(line)
        val lineEnd = layout.getLineEnd(line)
        var verse = scripture.verses.first!!.verse
        for (range in scripture.verses) {
            if (range.start <= lineStart) {
                verse = range.verse
            } else {
                if (range.start < lineEnd) verse = range.verse
                break
            }
        }
        return verse
    }

    // MARK: Scrolling

    /** The offset the reader is at, in dp from the top of the text. */
    val scrollOffset: Double get() = scroll.scrollY / density.toDouble()

    private var programmaticScroll = false

    private fun scrollTo(y: Int, animated: Boolean) {
        val target = y.coerceIn(0, scroll.maxScroll)
        // A scroll the host asks for ends the reader's own: what follows is not the reader moving the text.
        if (flinging) scroll.fling(0)
        removeCallbacks(settled)
        flinging = false
        programmaticScroll = true
        if (animated) scroll.smoothScrollTo(0, target) else scroll.scrollTo(0, target)
        programmaticScroll = false
    }

    /** Scrolls so the verse's first line sits at the top of the visible area, under any bar the insets describe. */
    fun scrollToVerse(verse: Int, animated: Boolean) = whenLaidOut {
        val top = verseTop(verse) ?: return@whenLaidOut
        currentVerse = verse
        scrollTo(y = top, animated = animated)
        reportScroll()
    }

    /** Scrolls so that `offset` (as `onScrolled` reports it, in dp) is at the top. */
    fun scrollToOffset(offset: Double, animated: Boolean) = whenLaidOut {
        scrollTo(y = (offset * density).roundToInt(), animated = animated)
        // The verse follows the position here: an offset says nothing about which verse was meant.
        currentVerse = verseAtTop()
        reportScroll()
    }

    /**
     * Keeps the character at a UTF-16 offset in view above `coveredBelow` dp at the foot of the visible area, which the host is about to
     * cover (0.3.1): scrolls only as far as that needs, with a little room, and not at all when the character's line already shows.
     */
    fun reveal(textOffset: Int, coveredBelow: Double, animated: Boolean) = whenLaidOut {
        val layout = textView.layout ?: return@whenLaidOut
        val line = layout.getLineForOffset(textOffset.coerceIn(0, layout.text.length))
        val lineTop = textView.totalPaddingTop + layout.getLineTop(line)
        val lineBottom = textView.totalPaddingTop + layout.getLineBottom(line)
        val room = (8 * density).roundToInt()
        val covered = (coveredBelow.coerceAtLeast(0.0) * density).roundToInt()
        val top = scroll.scrollY + scroll.paddingTop
        val bottom = scroll.scrollY + scroll.height - scroll.paddingBottom - covered
        val y = when {
            lineBottom + room > bottom -> scroll.scrollY + (lineBottom + room - bottom)
            lineTop < top -> scroll.scrollY - (top - lineTop + room)
            else -> return@whenLaidOut
        }
        scrollTo(y = y, animated = animated)
        currentVerse = verseAtTop()
        reportScroll()
    }

    /**
     * Goes to a verse the reader asked for: near the top with a little space above it (as far as the text allows), and dims the
     * text around it until the reader scrolls or taps.
     */
    fun focusVerse(verse: Int) = whenLaidOut {
        val top = verseTop(verse) ?: return@whenLaidOut
        val visible = (scroll.height - scroll.paddingTop - scroll.paddingBottom) / density
        val spacing = min(max(visible * 0.12f, 24f), 96f) * density
        currentVerse = verse
        focusedVerse = verse
        scrollTo(y = top - spacing.roundToInt(), animated = false)
        applyHighlights()
        reportScroll()
    }

    /** Ends the focus: everything back to its own colour. */
    fun clearVerseFocus() {
        if (focusedVerse == null) return
        focusedVerse = null
        applyHighlights()
    }

    private fun reportScroll() {
        lastReportedOffset = scrollOffset
        onScrolled?.invoke(lastReportedOffset)
    }

    private val userDriven: Boolean get() = !programmaticScroll && (touching || flinging)

    private fun scrolled() {
        val offset = scrollOffset
        val byReader = userDriven
        // The bar follows the scroll (`ScriptureBarScrollRule`); a touch near the bottom edge no longer brings it (0.2.10, as iOS's
        // 0.2.8). The text does not move past its top or its end here (Android has no bounce), so the rule never reads a spring back.
        if (onChromeRequest != null && byReader) {
            barScrollRule.update(offset = offset, maxOffset = scroll.maxScroll / density.toDouble())?.let { hide -> onChromeRequest?.invoke(hide) }
        }
        reportEndIfAtBottom(userDriven = byReader)
        if (abs(lastReportedOffset - offset) > 2) {
            // Only the reader's own scrolling moves the tracked verse: a scroll the host asked for has named its verse.
            if (byReader) {
                currentVerse = verseAtTop()
                clearVerseFocus()          // the reader moved the text: the focus has done its job
            }
            reportScroll()
        }
        if (flinging) settleSoon()
    }

    // MARK: Reaching the end

    private var reportedEnd = false

    /**
     * Reports the end of the text once: when the text fits the view, or when the reader has scrolled to the bottom (`userDriven`:
     * a scroll by the reader, not the view putting the text in place).
     */
    internal fun reportEndIfAtBottom(userDriven: Boolean) {
        if (reportedEnd || scripture == null || scroll.height <= 0 || textView.height <= 0) return
        val fits = scroll.maxScroll <= density
        if (!fits && !(userDriven && scroll.scrollY >= scroll.maxScroll - endSlackDp * density)) return
        reportedEnd = true
        onReachedEnd?.invoke()
    }

    // MARK: Highlights

    private var bookmarkHighlights: List<Highlight> = emptyList()
    private var searchHighlights: List<Highlight> = emptyList()
    private val paintedSpans = ArrayList<Any>()
    private val dimSpans = ArrayList<Any>()
    /** The ranges painted now, as start and length (tests). */
    internal var paintedHighlights: List<Pair<Int, Int>> = emptyList()
        private set
    /** The ranges dimmed now, as start and length (tests). */
    internal var dimmedRanges: List<Pair<Int, Int>> = emptyList()
        private set

    /** Bookmarked verses, each in its folder's colour (`#RRGGBB`, or empty for none). Search highlights stay. */
    fun setBookmarkHighlights(verses: List<Int>, hexColours: List<String>) {
        bookmarkHighlights = verses.zip(hexColours).map { (verse, hex) ->
            Highlight(Highlight.Target.verse(verse), style = HighlightStyle.bookmark(colour = hex.ifEmpty { null }))
        }
        applyHighlights()
    }

    /** Marks every occurrence of the words of a search, ignoring case. An empty list clears it. */
    fun highlightSearchTerms(terms: List<String>) {
        searchHighlights = scripture?.searchHits(for_ = skip.lib.Array(terms))?.let { kotlinList(it) } ?: emptyList()
        applyHighlights()
    }

    /** Marks the words that carry a Strong's number, after a Strong's search. */
    fun highlightStrongs(number: String) {
        searchHighlights = scripture?.strongsHits(for_ = number)?.let { kotlinList(it) } ?: emptyList()
        applyHighlights()
    }

    /**
     * Paints the focus and the highlights as spans on the text on show. None of them changes a measurement, so the text view only
     * draws again: the layout, the selection and the scroll position stay as they are.
     */
    private fun applyHighlights() {
        val scripture = scripture ?: return
        val theme = theme ?: return
        val text = textView.text as? Spannable ?: return
        val length = text.length
        for (span in dimSpans) text.removeSpan(span)
        for (span in paintedSpans) text.removeSpan(span)
        dimSpans.clear()
        paintedSpans.clear()

        // The focus: the text outside the verse at a third of its colour.
        val dimmed = ArrayList<Pair<Int, Int>>()
        focusedVerse?.let { focused -> scripture.verseRange(containing = focused) }?.let { verse ->
            val start = min(verse.start, length)
            val end = min(verse.start + verse.length, length)
            if (start > 0) dimmed.add(0 to start)
            if (end < length) dimmed.add(end to length - end)
        }
        for ((start, count) in dimmed) {
            val span = DimSpan(ScriptureTextTheme.dimmedAlpha)
            text.setSpan(span, start, start + count, Spannable.SPAN_EXCLUSIVE_EXCLUSIVE)
            dimSpans.add(span)
        }
        dimmedRanges = dimmed

        val painted = ArrayList<Pair<Int, Int>>()
        for (highlight in scripture.resolve(highlights = skip.lib.Array(bookmarkHighlights + searchHighlights))) {
            val start = highlight.start
            val end = highlight.start + highlight.length
            if (start < 0 || end > length || end <= start) continue
            val colours = theme.highlightColors(highlight.style)
            val spans = listOfNotNull(HighlightBackgroundSpan(colours.background), colours.text?.let { HighlightTextSpan(it) })
            for (span in spans) {
                text.setSpan(span, start, end, Spannable.SPAN_EXCLUSIVE_EXCLUSIVE)
                paintedSpans.add(span)
            }
            painted.add(start to highlight.length)
        }
        paintedHighlights = painted
    }

    // MARK: Taps

    /** The tap target under a point of the text view, or null. */
    internal fun tapTarget(x: Float, y: Float): TapTarget? {
        val scripture = scripture ?: return null
        val layout = textView.layout ?: return null
        val length = min(scripture.text.length, layout.text.length)
        if (length == 0) return null
        val pointX = x - textView.totalPaddingLeft
        val pointY = y - textView.totalPaddingTop
        if (pointY < 0 || pointY > layout.height) return null
        val line = layout.getLineForVertical(pointY.toInt())
        val offset = layout.getOffsetForHorizontal(line, pointX)
        // The offset is the nearest caret position; only accept a tap that is on a character, give or take a few dp. The caret may
        // sit before or after the character tapped, so try the characters around it. A verse number or a note marker is a character
        // or two wide and sits against a word, which may itself be tappable: within the slack the small target wins, so "1In"
        // opens verse 1's menu.
        val slack = tapSlackDp * density
        var word: TapTarget? = null
        for (candidate in intArrayOf(offset, offset - 1, offset - 2, offset + 1)) {
            if (candidate < 0 || candidate >= length) continue
            val rect = rectOfCharacter(candidate) ?: continue
            val squarely = rect.contains(pointX, pointY)
            rect.inset(-slack, -slack)
            if (!rect.contains(pointX, pointY)) continue
            val target = scripture.tapTarget(atUTF16Offset = candidate) ?: continue
            if (target.kind != TapKind.word) return target
            // A word is taken as before (the caret's character or the one before it); others only when tapped squarely.
            if (word == null && (candidate == offset || candidate == offset - 1 || squarely)) word = target
        }
        return word
    }

    /** The rectangle of one character in the layout's coordinates (tests and hit testing). */
    internal fun rectOfCharacter(offset: Int): RectF? {
        val layout = textView.layout ?: return null
        if (offset < 0 || offset >= layout.text.length) return null
        val line = layout.getLineForOffset(offset)
        val near = layout.getPrimaryHorizontal(offset)
        val far = if (offset + 1 < layout.getLineEnd(line)) {
            layout.getPrimaryHorizontal(offset + 1)
        } else if (layout.getParagraphDirection(line) == Layout.DIR_RIGHT_TO_LEFT) {
            layout.getLineLeft(line)
        } else {
            layout.getLineRight(line)
        }
        return RectF(min(near, far), layout.getLineTop(line).toFloat(), max(near, far), layout.getLineBottom(line).toFloat())
    }

    /** A point of this view in the text view's coordinates. */
    private fun pointInText(x: Float, y: Float): Pair<Float, Float> =
        Pair(x - scroll.left - textView.left + scroll.scrollX, y - scroll.top - textView.top + scroll.scrollY)

    /** A single tap: reports what was tapped, if it is something interactive and no text is selected. */
    internal fun reportTap(x: Float, y: Float) {
        if (textView.hasSelection() || touchBeganWhileScrolling) return
        val onTap = onTap ?: return
        val target = tapTarget(x, y) ?: return
        clearVerseFocus()          // a tap is as much a sign the reader is reading as a scroll is
        onTap(target)
    }

    /**
     * The rule for a plain tap: one on text that is not a marker, a link or a verse number, with no text selected and not stopping
     * a scroll. A tap on a word that only carries lexical data counts as plain.
     */
    internal fun reportPlainTap(x: Float, y: Float) {
        if (touchBeganWithSelection || touchBeganWhileScrolling || textView.hasSelection()) return
        clearVerseFocus()          // a short chapter cannot scroll, so a tap on the text ends the focus too
        tapTarget(x, y)?.let { target -> if (target.kind != TapKind.word) return }
        // A tap leaves the host's bar as it is (0.2.10, as iOS's 0.2.8): the bar follows the scroll and a push past the end, and
        // the host decides what a plain tap does (Automatic Fullscreen). `canHideChrome` is no longer asked.
        onGesture?.invoke(ScriptureViewerGesture.plainTap)
    }

    /**
     * The bar and a drag at the edges (0.2.10, as iOS's 0.2.8 and 0.2.9): a push past the end of the text (on a text too short to
     * scroll, any push up) shows the bar if hidden and hides it if shown, once per drag; a pull down past the top shows it. Each
     * after [ScriptureBarScrollRule.pushPastEnd] dp of the finger's travel past the edge.
     */
    private fun followPushWithBar() {
        val request = onChromeRequest ?: return
        if (!scrolls) return
        val threshold = ScriptureBarScrollRule.pushPastEnd * density
        if (barFollowsPushPastEnd && pulledUp > threshold && !pushToggledBar) {
            pushToggledBar = true
            request(barScrollRule.pushedPastEnd(at = scroll.maxScroll / density.toDouble()))
        } else if (barTogglesOnPullAtTop && pulledDown > threshold && !pushToggledBar) {
            // the pull toggles the bar, once per drag, as the push does (0.2.13)
            pushToggledBar = true
            request(barScrollRule.pulledPastTop(at = 0.0))
        } else if (!barTogglesOnPullAtTop && pulledDown > threshold && barScrollRule.hidden) {
            barScrollRule.reset(at = 0.0)
            request(false)
        }
    }

    /** A push past the end has shown or hidden the bar in this drag: the rest of the drag does not do it again. */
    private var pushToggledBar = false

    internal fun reportSwipe(left: Boolean) {
        // A drag that started a selection, or one that moves selection handles, is not a swipe.
        if (touchBeganWithSelection || textView.hasSelection()) return
        onGesture?.invoke(if (left) ScriptureViewerGesture.swipeLeft else ScriptureViewerGesture.swipeRight)
    }

    // MARK: Touches

    private val touchSlop = ViewConfiguration.get(context).scaledTouchSlop
    private var touching = false
    private var flinging = false
    private var downX = 0f
    private var downY = 0f
    private var pointers = 0
    private var movedPastSlop = false
    private var dragging = false
    private var touchBeganWithSelection = false
    private var touchBeganWhileScrolling = false
    private var topEdgeY: Float? = null
    private var bottomEdgeY: Float? = null
    private var pulledDown = 0f
    private var pulledUp = 0f
    private var threeFingerStartY: Float? = null
    private var threeFingerDragReported = false
    private val settled = Runnable { flinging = false }

    private fun settleSoon() {
        removeCallbacks(settled)
        postDelayed(settled, settleMillis)
    }

    private val gestures = GestureDetector(context, object : GestureDetector.SimpleOnGestureListener() {
        override fun onSingleTapUp(event: MotionEvent): Boolean {
            val (x, y) = pointInText(event.x, event.y)
            reportTap(x, y)
            return false
        }

        // Waits for a second tap not to come, so double-tapping a word still selects it.
        override fun onSingleTapConfirmed(event: MotionEvent): Boolean {
            val (x, y) = pointInText(event.x, event.y)
            reportPlainTap(x, y)
            return false
        }
    })

    /** Watches every touch on its way to the text and the scroll view; it takes none of them. */
    override fun dispatchTouchEvent(event: MotionEvent): Boolean {
        watch(event)
        return super.dispatchTouchEvent(event)
    }

    private fun watch(event: MotionEvent) {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                touching = true
                downX = event.x
                downY = event.y
                pointers = 1
                movedPastSlop = false
                dragging = false
                topEdgeY = null
                bottomEdgeY = null
                pulledDown = 0f
                pulledUp = 0f
                threeFingerStartY = null
                // Whether text was selected or the text was moving as the touch began: a tap that stops a scroll, or one that
                // clears a selection, is not a plain tap.
                touchBeganWithSelection = textView.hasSelection()
                touchBeganWhileScrolling = flinging
                removeCallbacks(settled)
                flinging = false
                pushToggledBar = false
            }
            MotionEvent.ACTION_POINTER_DOWN -> {
                pointers = max(pointers, event.pointerCount)
                if (event.pointerCount == 3) {
                    threeFingerStartY = centreY(event)
                    threeFingerDragReported = false
                }
            }
            MotionEvent.ACTION_MOVE -> {
                val dx = event.x - downX
                val dy = event.y - downY
                if (!movedPastSlop && (abs(dx) > touchSlop || abs(dy) > touchSlop)) {
                    movedPastSlop = true
                    // A finger that sets off sideways before a long press is due is swiping: the text's long press would otherwise go
                    // off under a slow swipe (a view keeps its long press while the finger stays inside it) and select a word, and a
                    // swipe that ends in a selection is not one. A long press to select holds still first, so it is not touched.
                    if (event.pointerCount == 1 && abs(dx) > abs(dy) && event.eventTime - event.downTime < ViewConfiguration.getLongPressTimeout()) {
                        textView.cancelLongPress()
                    }
                }
                if (event.pointerCount == 1 && !dragging && abs(dy) > touchSlop && abs(dy) > abs(dx)) {
                    dragging = true
                    // a drag begun since the text showed hands the bar to the scroll rule
                    barSettlesForNewText = false
                }
                if (dragging && event.pointerCount == 1) {
                    trackPull(event.y)
                    followPushWithBar()
                }
                if (event.pointerCount == 3) {
                    threeFingerStartY?.let { start -> reportThreeFingerDrag(verticalDistance = centreY(event) - start) }
                }
            }
            MotionEvent.ACTION_UP -> {
                touching = false
                showHeldSelectionMenu()
                if (pointers == 2 && !movedPastSlop && event.eventTime - event.downTime < twoFingerTapMillis) {
                    onGesture?.invoke(ScriptureViewerGesture.twoFingerTap)
                }
                if (dragging && pointers == 1 && !touchBeganWithSelection && !textView.hasSelection()) dragEnded()
                // A swipe is decided when the finger lifts, by how far it went and which way, at any speed: a fling's speed was the
                // rule, and an unhurried swipe (or a mouse's drag in the emulator) changed nothing.
                val dx = event.x - downX
                val dy = event.y - downY
                if (pointers == 1 && !dragging && abs(dx) >= swipeDistanceDp * density && abs(dx) > 2 * abs(dy)) reportSwipe(left = dx < 0)
            }
            MotionEvent.ACTION_CANCEL -> {
                // A parent took the touch (a pager, a sheet): nothing of it is a gesture of the reader's.
                touching = false
                pointers = 0
                showHeldSelectionMenu()
            }
        }
        gestures.onTouchEvent(event)
    }

    private fun centreY(event: MotionEvent): Float {
        var sum = 0f
        for (index in 0 until event.pointerCount) sum += event.getY(index)
        return sum / event.pointerCount
    }

    /** How far the finger has gone on dragging after the text reached its top or its end. */
    private fun trackPull(y: Float) {
        if (!scroll.canScrollVertically(-1)) {
            val edge = topEdgeY ?: y.also { topEdgeY = it }
            pulledDown = y - edge
        } else {
            topEdgeY = null
            pulledDown = 0f
        }
        if (!scroll.canScrollVertically(1)) {
            val edge = bottomEdgeY ?: y.also { bottomEdgeY = it }
            pulledUp = edge - y
        } else {
            bottomEdgeY = null
            pulledUp = 0f
        }
    }

    private fun dragEnded() {
        val threshold = (if (theme?.isWide == true) widePullDp else phonePullDp) * density
        if (scrolls) {
            flinging = true
            settleSoon()
        }
        if (pullChangesChapter && pulledDown >= threshold) {
            onPull?.invoke(ScriptureViewerPull.previousChapter)
        } else if (pullChangesChapter && pulledUp >= threshold) {
            onPull?.invoke(ScriptureViewerPull.nextChapter)
        } else if (reportsDragEnd) {
            onGesture?.invoke(ScriptureViewerGesture.dragEnded)
        }
        // A drag at the end of the text moves nothing here, so no scroll says the reader is there: the drag does.
        reportEndIfAtBottom(userDriven = true)
    }

    /** A three-finger vertical drag of at least 100 dp; reported once for each drag. */
    internal fun reportThreeFingerDrag(verticalDistance: Float) {
        if (threeFingerDragReported || abs(verticalDistance) < threeFingerDragDp * density) return
        threeFingerDragReported = true
        onGesture?.invoke(ScriptureViewerGesture.threeFingerDrag)
    }

    /** Starts a new three-finger drag (tests; the touches do this themselves). */
    internal fun resetThreeFingerDrag() { threeFingerDragReported = false }

    // MARK: Selection and copy

    private var selectedLength = 0
    /** The host's menu was held back while the finger that began or moved the selection was down (0.4.1). */
    private var selectionMenuHeld = false

    /** The host's menu, held back while the finger was down, comes as it lifts: after the text view has taken the lift, so the
     *  selection is the one the finger ended on. */
    private fun showHeldSelectionMenu() {
        if (!selectionMenuHeld) return
        selectionMenuHeld = false
        post {
            val (start, length) = selectedRange
            if (hostSelectionMenu && actionMode != null && length > 0) onSelectionMenu?.invoke(start, length)
        }
    }

    /** Tells the host its menu may show for a selection, unless a finger on the text is still choosing it (a long press, and the
     *  drag after it): then the menu is held back until the finger lifts, and the host told to put it away meanwhile. */
    private fun offerSelectionMenu(start: Int, length: Int) {
        if (touching) {
            selectionMenuHeld = true
            onSelectionMenuHide?.invoke()
        } else {
            onSelectionMenu?.invoke(start, length)
        }
    }
    /** The selection changed in this turn of the main thread: a menu refresh now is a handle being dragged, not let go. */
    private var selectionJustChanged = false

    private fun selectionChanged(start: Int, length: Int) {
        if (!selectionJustChanged) {
            selectionJustChanged = true
            post { selectionJustChanged = false }
        }
        // A long press beside the end of a line selects its line break and nothing else: that is no selection to the reader.
        // (Only as a selection begins: while a handle is dragged, the selection may pass through a space.)
        val text = textView.text
        if (selectedLength == 0 && length > 0 && start + length <= text.length && text.subSequence(start, start + length).isBlank()) {
            post { if (textView.hasSelection() && selectedRange == Pair(start, length)) clearSelection() }
            return
        }
        if (length == selectedLength && length == 0) return
        selectedLength = length
        onSelectionChange?.invoke(start, length)
    }

    /** What is selected, as UTF-16 offsets and the verses it touches, or null when nothing is. */
    fun selection(start: Int, length: Int): ScriptureSelection? {
        val scripture = scripture ?: return null
        if (length <= 0) return null
        return ScriptureSelection(start = start, length = length, verses = scripture.copiedText(utf16Start = start, length = length).verses)
    }

    val selectedRange: Pair<Int, Int>
        get() {
            val start = max(min(textView.selectionStart, textView.selectionEnd), 0)
            val end = max(max(textView.selectionStart, textView.selectionEnd), 0)
            return Pair(start, end - start)
        }

    /** Selects a range of the text (tests, and hosts that select a verse). */
    internal fun select(start: Int, length: Int) {
        val text = textView.text as? Spannable ?: return
        Selection.setSelection(text, start.coerceIn(0, text.length), (start + length).coerceIn(0, text.length))
    }

    fun clearSelection() {
        actionMode?.finish()
        val text = textView.text as? Spannable ?: return
        if (textView.hasSelection()) Selection.setSelection(text, max(textView.selectionEnd, 0))
    }

    /**
     * The selected text as the reader copies it: the reference line when the selection takes in a verse number, then the words
     * without note letters, markers or joiners. Null when nothing is selected.
     */
    internal fun copiedSelection(): String? {
        val scripture = scripture ?: return null
        val (start, length) = selectedRange
        if (length <= 0) return null
        val copied = scripture.copiedText(utf16Start = start, length = length)
        if (!copied.takesInVerseNumber) return copied.text
        val verses = copied.verses ?: return copied.text
        val reference = copyReference?.invoke(verses.start, verses.endInclusive)
        return if (reference.isNullOrEmpty()) copied.text else reference + "\n" + copied.text
    }

    private fun shareSelection(text: String) {
        onShare?.let { share ->
            share(text)
            return
        }
        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
        context.startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    /** The selection menu: the host's items first, then the system's. Copy and Share take the text from the model (see `ReaderTextView`).
     *  When the host shows its own menu, the system's is left empty (an empty floating toolbar is not shown) and the host is told. */
    private inner class SelectionMenu : ActionMode.Callback {
        override fun onCreateActionMode(mode: ActionMode, menu: Menu): Boolean {
            actionMode = mode
            if (hostSelectionMenu) {
                menu.clear()
                val (start, length) = selectedRange
                if (length > 0) offerSelectionMenu(start, length)
                return true
            }
            menuItems.forEachIndexed { index, item ->
                // Before the system's own (Copy, Share, Select all), in the host's order: the toolbar puts items that must show first.
                menu.add(hostMenuGroup, hostMenuFirstId + index, 0, item.title).setShowAsAction(MenuItem.SHOW_AS_ACTION_ALWAYS)
            }
            return true
        }

        // the system adds its smart-selection items later (Define, Translate) and asks again: they go too when the host has the menu.
        // It asks again as a selection handle moves the selection (in the same turn as the change) and once the handle is let go (on
        // its own, when the text classifier is done): the host is told again then, so its menu, put away while the selection changed,
        // comes back for the selection as it now is, not while the handle is dragged (0.3.3).
        override fun onPrepareActionMode(mode: ActionMode, menu: Menu): Boolean {
            if (!hostSelectionMenu) return false
            menu.clear()
            val (start, length) = selectedRange
            if (length > 0 && selectionJustChanged) onSelectionMenuHide?.invoke()
            if (length > 0 && !selectionJustChanged) offerSelectionMenu(start, length)
            return true
        }

        override fun onActionItemClicked(mode: ActionMode, item: MenuItem): Boolean {
            if (item.groupId != hostMenuGroup) return false
            val chosen = menuItems.getOrNull(item.itemId - hostMenuFirstId) ?: return false
            val (start, length) = selectedRange
            onMenuItem?.invoke(chosen.id, start, length)
            return true
        }

        override fun onDestroyActionMode(mode: ActionMode) {
            if (actionMode === mode) actionMode = null
        }
    }

    /** The host's items as the selection menu would show them, and the choice of one (tests). */
    internal fun chooseMenuItem(id: String) {
        val (start, length) = selectedRange
        if (menuItems.any { it.id == id }) onMenuItem?.invoke(id, start, length)
    }

    companion object {
        /** How close to the bottom counts as the end, in dp: the last line is in view. */
        const val endSlackDp = 40f
        /** How far beside a character a tap still counts as on it, in dp. */
        const val tapSlackDp = 6f
        /** When a new text's bar is settled, in milliseconds after its layout: at once, and again as it settles (iOS: 0, 0.15, 0.5 s). */
        val barSettleDelays = longArrayOf(0L, 150L, 500L)
        /** A swipe left or right is at least this far, and more than twice as far sideways as up or down, at any speed. */
        const val swipeDistanceDp = 64f
        const val threeFingerDragDp = 100f
        const val twoFingerTapMillis = 400L
        /**
         * How far the finger must go on past the top or the end for a pull, in dp. Twice the iOS thresholds (65 and 130 points of
         * overscroll), because there the text follows a pull at about half the finger's speed and here it does not move at all.
         */
        const val phonePullDp = 130f
        const val widePullDp = 260f
        /** A fling is over when the text has not moved for this long. */
        const val settleMillis = 120L
        private const val hostMenuGroup = 0x5356
        private const val hostMenuFirstId = 0x53560000
    }
}

/** A Kotlin list of what a collection of the core holds. */
internal fun <Element> kotlinList(elements: Iterable<Element>): List<Element> {
    val list = ArrayList<Element>()
    for (element in elements) list.add(element)
    return list
}

/** The scroll view behind the reader. */
internal class ReaderScrollView(context: Context) : NestedScrollView(context) {

    var scrollingEnabled = true
    var onScroll: (() -> Unit)? = null
    var followsCursor: () -> Boolean = { false }

    /** The furthest the text scrolls, in pixels. */
    val maxScroll: Int
        get() {
            val child = getChildAt(0) ?: return 0
            return max(0, child.height + paddingTop + paddingBottom - height)
        }

    override fun onScrollChanged(left: Int, top: Int, oldLeft: Int, oldTop: Int) {
        super.onScrollChanged(left, top, oldLeft, oldTop)
        onScroll?.invoke()
    }

    // A viewer that sizes to its text leaves every drag to whatever scrolls around it.
    override fun onInterceptTouchEvent(event: MotionEvent): Boolean = scrollingEnabled && super.onInterceptTouchEvent(event)

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean = scrollingEnabled && super.onTouchEvent(event)

    override fun computeScrollDeltaToGetChildRectOnScreen(rect: Rect): Int =
        if (scrollingEnabled && followsCursor()) super.computeScrollDeltaToGetChildRectOnScreen(rect) else 0
}

/** The text view behind the reader: Copy and Share take the text from the model, not the characters on screen. */
@SuppressLint("AppCompatCustomView", "ViewConstructor")
internal class ReaderTextView(context: Context) : TextView(context) {

    var onSelection: ((Int, Int) -> Unit)? = null
    var copyText: (() -> String?)? = null
    /** Puts copied text on the system clipboard. A test replaces it to see what Copy put there: an app may read the clipboard only
     *  while its window has focus, which a test cannot count on. */
    var putOnClipboard: (String) -> Unit = { text ->
        val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        clipboard.setPrimaryClip(ClipData.newPlainText(null, text))
    }
    var afterCopy: (() -> Unit)? = null
    var share: ((String) -> Unit)? = null
    /** The direction of every paragraph, whatever its first letter is. */
    var paragraphDirection: TextDirectionHeuristic? = null

    @Suppress("UNNECESSARY_SAFE_CALL", "USELESS_ELVIS")
    override fun getTextDirectionHeuristic(): TextDirectionHeuristic = paragraphDirection ?: super.getTextDirectionHeuristic()

    private val underlinePaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val glossPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { textAlign = Paint.Align.CENTER }

    /** The text, then the underlines of the words shown as links (`LinkUnderlineSpan`) on the lines being drawn. */
    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val layout = layout ?: return
        val clip = Rect()
        if (!canvas.getClipBounds(clip)) return
        val first = layout.getLineForVertical(max(clip.top - totalPaddingTop, 0))
        val last = layout.getLineForVertical(max(clip.bottom - totalPaddingTop, 0))
        for ((rect, colour) in linkUnderlines(first, last)) {
            underlinePaint.color = colour
            canvas.drawRect(rect, underlinePaint)
        }
        for (gloss in rubyGlosses(first, last)) {
            glossPaint.color = gloss.colour
            glossPaint.textSize = gloss.sizePx
            canvas.drawText(gloss.text, gloss.x, gloss.baseline, glossPaint)
        }
    }

    /** A ruby gloss as drawn: its text, its size, the middle of its base and its baseline in the view's coordinates, its colour. */
    internal class Gloss(val text: String, val sizePx: Float, val x: Float, val baseline: Float, val colour: Int)

    /**
     * The ruby glosses on lines `first` to `last` (0.5.0): for each part of a base on a line, its gloss centred over it, just above the
     * base's letters, in the room `RubySpan` makes there, and in the base's colour (faded with it round a verse in focus).
     */
    internal fun rubyGlosses(first: Int, last: Int): List<Gloss> {
        val layout = layout ?: return emptyList()
        val text = text as? Spanned ?: return emptyList()
        if (layout.lineCount == 0 || last < first) return emptyList()
        val spans = text.getSpans(layout.getLineStart(first), layout.getLineEnd(last), RubySpan::class.java)
        if (spans.isEmpty()) return emptyList()
        val result = ArrayList<Gloss>()
        for (span in spans) {
            val spanStart = text.getSpanStart(span)
            val spanEnd = text.getSpanEnd(span)
            for (line in max(layout.getLineForOffset(spanStart), first)..min(layout.getLineForOffset(spanEnd - 1), last)) {
                val start = max(spanStart, layout.getLineStart(line))
                val end = min(spanEnd, layout.getLineEnd(line))
                if (end <= start) continue
                val a = layout.getPrimaryHorizontal(start)
                val b = if (end < layout.getLineEnd(line) || end == text.length) layout.getPrimaryHorizontal(end)
                        else layout.getPrimaryHorizontal(end - 1) + layout.paint.measureText(text, end - 1, end)
                val colours = text.getSpans(start, start + 1, android.text.style.ForegroundColorSpan::class.java)
                    .filter { it !is HighlightTextSpan }
                var colour = colours.lastOrNull()?.foregroundColor ?: currentTextColor
                if (text.getSpans(start, start + 1, DimSpan::class.java).isNotEmpty()) {
                    colour = (colour and 0x00FFFFFF) or (((colour ushr 24) * ScriptureTextTheme.dimmedAlpha).roundToInt() shl 24)
                }
                val baseline = totalPaddingTop + layout.getLineBaseline(line) + layout.paint.fontMetrics.ascent - span.glossPx * 0.2f
                result.add(Gloss(span.gloss, span.glossPx, totalPaddingLeft + (a + b) / 2, baseline, colour))
            }
        }
        return result
    }

    /**
     * The underlines of the words shown as links on lines `first` to `last`, in the view's coordinates, with their colours: for each part
     * of a linked word (or words) on a line, from its first character's edge to its last's, inset at both ends (0.3.1).
     */
    internal fun linkUnderlines(first: Int, last: Int): List<Pair<RectF, Int>> {
        val layout = layout ?: return emptyList()
        val text = text as? Spanned ?: return emptyList()
        if (layout.lineCount == 0 || last < first) return emptyList()
        val spans = text.getSpans(layout.getLineStart(first), layout.getLineEnd(last), LinkUnderlineSpan::class.java)
        if (spans.isEmpty()) return emptyList()
        val density = resources.displayMetrics.density
        val result = ArrayList<Pair<RectF, Int>>()
        for (span in spans) {
            val spanStart = text.getSpanStart(span)
            val spanEnd = text.getSpanEnd(span)
            for (line in max(layout.getLineForOffset(spanStart), first)..min(layout.getLineForOffset(spanEnd), last)) {
                // the part of the word on this line, without the space a line break leaves at its end
                var start = max(spanStart, layout.getLineStart(line))
                var end = min(spanEnd, layout.getLineEnd(line))
                while (end > start && Character.isWhitespace(text[end - 1])) end--
                while (start < end && Character.isWhitespace(text[start])) start++
                if (end <= start) continue
                val a = layout.getPrimaryHorizontal(start)
                val b = if (end < layout.getLineEnd(line) || end == text.length) layout.getPrimaryHorizontal(end)
                        else layout.getPrimaryHorizontal(end - 1) + layout.paint.measureText(text, end - 1, end)
                val left = min(a, b)
                val right = max(a, b)
                val size = textSize
                val inset = LinkUnderline.inset(right - left, size)
                if (right - left - 2 * inset <= 0f) continue
                // the line fades with its word (the text dimmed round a verse in focus)
                val dim = text.getSpans(start, start + 1, DimSpan::class.java).isNotEmpty()
                val colour = if (dim) (span.colour and 0x00FFFFFF) or (((span.colour ushr 24) * ScriptureTextTheme.dimmedAlpha).roundToInt() shl 24)
                    else span.colour
                val thickness = LinkUnderline.thickness(size, density)
                val y = totalPaddingTop + layout.getLineBaseline(line) + LinkUnderline.offset(size, density)
                result.add(RectF(totalPaddingLeft + left + inset, y - thickness / 2, totalPaddingLeft + right - inset, y + thickness / 2) to colour)
            }
        }
        return result
    }

    override fun onSelectionChanged(selStart: Int, selEnd: Int) {
        super.onSelectionChanged(selStart, selEnd)
        // Also called while the superclass is being made, before this class's properties exist.
        @Suppress("UNNECESSARY_SAFE_CALL")
        onSelection?.invoke(max(min(selStart, selEnd), 0), max(max(selStart, selEnd), 0))
    }

    override fun onTextContextMenuItem(id: Int): Boolean {
        when (id) {
            android.R.id.copy -> copyText?.invoke()?.let { text ->
                putOnClipboard(text)
                afterCopy?.invoke()
                return true
            }
            android.R.id.shareText -> copyText?.invoke()?.let { text ->
                share?.invoke(text)
                afterCopy?.invoke()
                return true
            }
        }
        return super.onTextContextMenuItem(id)
    }
}
