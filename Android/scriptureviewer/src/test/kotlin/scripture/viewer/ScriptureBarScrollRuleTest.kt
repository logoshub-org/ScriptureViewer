// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

package scripture.viewer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * When scrolling hides the host's bars and when it brings them back (plan D107, D165): the rule both platforms' viewers apply, case
 * for case the Swift's (`Tests/ScriptureViewerContractTests/ScriptureBarScrollRuleTests.swift`).
 */
class ScriptureBarScrollRuleTest {

    @Test
    fun theRuleCanBeToldTheBarWasHiddenAndScrollingUpBringsItBack() {
        val rule = ScriptureBarScrollRule()
        rule.forceHidden(at = 500.0)
        assertTrue(rule.hidden)
        assertNull("a small move up does nothing", rule.update(offset = 480.0, maxOffset = 2000.0))
        assertEquals("more than 40 points up shows it", false, rule.update(offset = 440.0, maxOffset = 2000.0))
    }

    @Test
    fun scrollingDownHidesAfterTheThresholdAndUpShows() {
        val rule = ScriptureBarScrollRule()
        assertNull("at the top: shown, nothing changes", rule.update(offset = 0.0, maxOffset = 2000.0))
        assertNull("under the threshold", rule.update(offset = 30.0, maxOffset = 2000.0))
        assertEquals("40 points down hides", true, rule.update(offset = 80.0, maxOffset = 2000.0))
        assertNull("already hidden", rule.update(offset = 400.0, maxOffset = 2000.0))
        assertNull("a wobble up does nothing", rule.update(offset = 380.0, maxOffset = 2000.0))
        assertEquals("more than 40 points up from the lowest shows", false, rule.update(offset = 350.0, maxOffset = 2000.0))
        assertNull(rule.update(offset = 360.0, maxOffset = 2000.0))
        assertEquals("and down again hides", true, rule.update(offset = 420.0, maxOffset = 2000.0))
    }

    @Test
    fun scrollingBackToTheTopShowsTheBarButTheEndDoesNot() {
        val rule = ScriptureBarScrollRule()
        assertEquals(true, rule.update(offset = 100.0, maxOffset = 2000.0))
        assertNull(rule.update(offset = 500.0, maxOffset = 2000.0))
        assertNull("the end of the text leaves the bar hidden", rule.update(offset = 1999.5, maxOffset = 2000.0))
        assertTrue(rule.hidden)
        assertEquals("back up to the top", false, rule.update(offset = 0.5, maxOffset = 2000.0))
    }

    /** A long text starts with the bar away: being at the top does not bring it; scrolling up does, here a pull down at the top. */
    @Test
    fun aTextThatStartsWithTheBarAwayKeepsItAwayAtTheTop() {
        val rule = ScriptureBarScrollRule()
        rule.forceHidden(at = 0.0)
        assertNull("the first touch at the top leaves it away", rule.update(offset = 0.5, maxOffset = 2000.0))
        assertNull(rule.update(offset = 0.0, maxOffset = 2000.0))
        assertNull("reading down, still away", rule.update(offset = 200.0, maxOffset = 2000.0))
        assertEquals("scrolling up brings it", false, rule.update(offset = 150.0, maxOffset = 2000.0))
        rule.forceHidden(at = 0.0)
        assertEquals("and so does a pull down at the top", false, rule.update(offset = -45.0, maxOffset = 2000.0))
    }

    @Test
    fun textThatDoesNotScrollNeverHidesTheBar() {
        val rule = ScriptureBarScrollRule()
        assertNull(rule.update(offset = 60.0, maxOffset = 0.0))
        assertFalse(rule.hidden)
    }

    @Test
    fun aTapShowsTheBarAndRestartsTheRule() {
        val rule = ScriptureBarScrollRule()
        rule.update(offset = 100.0, maxOffset = 2000.0)
        rule.update(offset = 300.0, maxOffset = 2000.0)
        assertTrue(rule.hidden)
        rule.reset(at = 300.0)
        assertFalse(rule.hidden)
        assertNull(rule.update(offset = 320.0, maxOffset = 2000.0))
        assertEquals(true, rule.update(offset = 400.0, maxOffset = 2000.0))
    }

    @Test
    fun aPushPastTheEndShowsOrHidesTheBarAndScrollingGoesOnFromThere() {
        val rule = ScriptureBarScrollRule()
        assertTrue("shown: the push hides it", rule.pushedPastEnd(at = 1000.0))
        assertFalse("hidden: the push shows it", rule.pushedPastEnd(at = 1000.0))
        assertTrue(rule.pushedPastEnd(at = 1000.0))
        assertNull("a wobble back does nothing", rule.update(offset = 980.0, maxOffset = 1000.0))
        assertEquals("scrolling back up from the end shows it", false, rule.update(offset = 950.0, maxOffset = 1000.0))
    }

    @Test
    fun aDifferentThresholdMovesTheBarSooner() {
        val rule = ScriptureBarScrollRule(threshold = 10.0)
        assertNull(rule.update(offset = 5.0, maxOffset = 2000.0))
        assertEquals(true, rule.update(offset = 30.0, maxOffset = 2000.0))
    }

    /**
     * A host that brings the bar back in its own way: scrolling up leaves it away; a push past the end brings it, and the host showing
     * it (`reset`) lets scrolling down hide it again.
     */
    @Test
    fun withoutScrollUpOnlyAPushOrTheHostBringsTheBarBack() {
        val rule = ScriptureBarScrollRule(showsOnScrollUp = false)
        assertEquals("scrolling down hides, as before", true, rule.update(offset = 100.0, maxOffset = 2000.0))
        assertNull(rule.update(offset = 600.0, maxOffset = 2000.0))
        assertNull("a long scroll up leaves it away", rule.update(offset = 100.0, maxOffset = 2000.0))
        assertNull("and so does the top", rule.update(offset = 0.0, maxOffset = 2000.0))
        assertFalse("a push past the end brings it", rule.pushedPastEnd(at = 2000.0))
        assertNull(rule.update(offset = 2000.0 - 30, maxOffset = 2000.0))
        assertNull("shown: scrolling up keeps it", rule.update(offset = 1500.0, maxOffset = 2000.0))
        assertEquals("and scrolling down hides it again", true, rule.update(offset = 1600.0, maxOffset = 2000.0))
        rule.reset(at = 1600.0)
        assertFalse("the host showed it", rule.hidden)
        assertEquals("scrolling down from there hides it", true, rule.update(offset = 1700.0, maxOffset = 2000.0))
    }

    /** A pull at the top that toggles the bar, as the push past the end does. */
    @Test
    fun aPullPastTheTopTogglesTheBar() {
        val rule = ScriptureBarScrollRule(showsOnScrollUp = false)
        assertTrue("shown: the pull hides it", rule.pulledPastTop(at = 0.0))
        assertFalse("hidden: the pull shows it", rule.pulledPastTop(at = 0.0))
        assertEquals("and scrolling down hides it again", true, rule.update(offset = 60.0, maxOffset = 2000.0))
    }
}
