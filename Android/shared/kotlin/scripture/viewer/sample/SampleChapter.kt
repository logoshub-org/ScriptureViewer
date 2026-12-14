// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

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
