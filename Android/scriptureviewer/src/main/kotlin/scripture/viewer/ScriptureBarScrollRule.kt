// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

package scripture.viewer

import kotlin.math.max
import kotlin.math.min

/**
 * When scrolling should hide the host's bar (the app's icon bar) and when it should bring it back: down hides it, up shows it, each
 * after a few dozen points so a wobble does nothing; a push past the end of the text (or on a text too short to scroll) shows or hides
 * it ([pushedPastEnd]). The top of the text does not show it of itself: a long text starts with the bar away ([forceHidden]), and
 * scrolling back up to the top brings it as any scroll up does. A host may ask that scrolling up leave the bar away ([showsOnScrollUp]
 * false): only a push past the end, a pull at the top or the host itself ([reset]) then brings it. A plain value, so the rule is tested
 * without a scroll view; the Kotlin of `Sources/ScriptureViewer/ScriptureBarScrollRule.swift`, so both platforms' viewers apply the same
 * one.
 */
class ScriptureBarScrollRule(
    /** How far the text must move one way, in points (dp), before the bar follows. */
    val threshold: Double = 40.0,
    /** Whether scrolling up shows a hidden bar. Off, the host brings the bar back in its own way (a grab handle) and says so with [reset]. */
    var showsOnScrollUp: Boolean = true,
) {
    var hidden = false
        private set
    private var anchor = 0.0

    /**
     * Feeds one scroll position ([offset] from the top of the text, [maxOffset] the furthest the text scrolls). Returns the new state
     * when it changed, or null.
     */
    fun update(offset: Double, maxOffset: Double): Boolean? {
        val before = hidden
        if (maxOffset <= 0) {
            hidden = false
            anchor = offset
        } else if (!hidden) {
            anchor = min(anchor, offset)
            if (offset - anchor > threshold) {
                hidden = true
                anchor = offset
            }
        } else if (showsOnScrollUp) {
            anchor = max(anchor, offset)
            if (anchor - offset > threshold) {
                hidden = false
                anchor = offset
            }
        } else {
            anchor = offset
        }
        return if (hidden == before) null else hidden
    }

    /**
     * The reader pushed past the end of the text (on a text too short to scroll, any push up): the bar is shown if it was hidden and
     * hidden if it was shown, and scrolling goes on from [at], the end. Returns whether the bar is now hidden.
     */
    fun pushedPastEnd(at: Double): Boolean {
        hidden = !hidden
        anchor = at
        return hidden
    }

    /**
     * The reader pulled down past the top of the text (on a text too short to scroll, any pull down), where the host has the pull toggle
     * the bar: shown if it was hidden, hidden if it was shown. Returns whether the bar is now hidden.
     */
    fun pulledPastTop(at: Double): Boolean {
        hidden = !hidden
        anchor = at
        return hidden
    }

    /** The bar was shown by something else: start again from here. */
    fun reset(at: Double) {
        hidden = false
        anchor = at
    }

    /** The bar was hidden by something else (a new long text, the host's own reason): scrolling up from here brings it back. */
    fun forceHidden(at: Double) {
        hidden = true
        anchor = at
    }

    companion object {
        /** How far past the end of the text, in points (dp), a push must take it before the bar is shown or hidden. */
        const val pushPastEnd: Double = 40.0
    }
}
