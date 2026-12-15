// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

package scripture.viewer.sample

import android.content.res.AssetManager
import org.logoshub.ebiblia.EbScriptureText

/**
 * Psalm 119 of the KJV, as eBiblia's text JSON (`EbScriptureText.fromJson`): the chapter the demo shows and the tests measure. The
 * files are the iOS tests' fixtures (`Tests/ScriptureViewerTests/Fixtures`), made by eBiblia, which parses and presents.
 */
object SampleChapter {

    /** Psalm 119 with headings, or with Strong's and morphology markers too. */
    fun psalm119(assets: AssetManager, markers: Boolean = false): EbScriptureText =
        fromJson(text(assets, if (markers) "psalm119_markers.json" else "psalm119_default.json"))

    /** A file's text. */
    fun text(assets: AssetManager, file: String): String = assets.open(file).use { it.readBytes().toString(Charsets.UTF_8) }

    /** A text from its JSON. */
    fun fromJson(json: String): EbScriptureText = EbScriptureText.fromJson(json)
}
