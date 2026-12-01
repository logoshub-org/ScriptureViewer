// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

package scripture.viewer.sample

import android.content.res.AssetManager
import org.json.JSONArray
import scripture.text.ChapterEntries
import scripture.text.Presentation
import scripture.text.ScriptureContentProfile
import scripture.text.ScriptureDisplayOptions
import scripture.text.ScriptureModuleFacts
import scripture.text.ScriptureSourceType
import scripture.text.ScriptureText
import scripture.text.gbf.GBFParser
import scripture.text.osis.OSISParser

/**
 * Psalm 119 of the KJV, parsed on the device from its raw OSIS by the transpiled core: the chapter the demo shows and the tests
 * measure. The entries are the file the core's parity test reads (`Transpile/Tests/ScriptureTextOSISTests/Resources/entries.json`).
 */
object SampleChapter {

    fun psalm119(assets: AssetManager, markers: Boolean = false, versePerLine: Boolean = false): ScriptureText =
        parse(rawEntries(assets), markers = markers, versePerLine = versePerLine)

    /** The chapter's entries as SWORD stores them: the chapter heading, then one entry of raw markup for each verse. */
    fun rawEntries(assets: AssetManager, file: String = "entries.json"): List<String> {
        val strings = JSONArray(assets.open(file).bufferedReader().use { it.readText() })
        val entries = ArrayList<String>()
        for (index in 0 until strings.length()) entries.add(strings.getString(index))
        return entries
    }

    /** A GBF commentary chapter (TFG Matthew 1: notes and reference marks) through the GBF parser, as the module source reads one. */
    fun parseGBFCommentary(strings: List<String>): ScriptureText {
        val raw = ArrayList<ChapterEntries.Entry>()
        for (index in strings.indices) raw.add(ChapterEntries.Entry(verse = index, text = strings[index]))
        // headings and notes shown: a presentation's defaults (0.3.0 parses everything and presents per option)
        return GBFParser(profile = ScriptureContentProfile.commentary).parse(ChapterEntries.shown(skip.lib.Array(raw))).present(Presentation())
    }

    /** The parse alone, which is what the benchmark times. */
    fun parse(strings: List<String>, markers: Boolean = false, versePerLine: Boolean = false): ScriptureText {
        val raw = ArrayList<ChapterEntries.Entry>()
        for (index in strings.indices) raw.add(ChapterEntries.Entry(verse = index, text = strings[index]))

        val display = ScriptureDisplayOptions()
        display.headings = true
        display.strongs = markers
        display.morph = markers
        display.versePerLine = versePerLine

        val facts = ScriptureModuleFacts(name = "KJV", sourceType = ScriptureSourceType.osis, versification = "KJV")
        val options = OSISParser.Options()
        options.quoteMarks = facts.osisQToTick
        // The reader's preferences, through the module's filters, are the presentation's (0.3.0).
        val presentation = Presentation(display = display, transforms = facts.textTransforms(greekAccents = display.greekAccents,
            hebrewPoints = display.hebrewPoints, hebrewCantillation = display.hebrewCantillation))

        val entries = ArrayList<OSISParser.VerseEntry>()
        for (entry in ChapterEntries.shown(skip.lib.Array(raw))) entries.add(OSISParser.VerseEntry(verse = entry.verse, osis = entry.text))
        return OSISParser(options = options, profile = ScriptureContentProfile.chapter)
            .parse(skip.lib.Array(entries), identity = facts.identity(book = "Ps", chapter = 119))
            .present(presentation)
    }
}
