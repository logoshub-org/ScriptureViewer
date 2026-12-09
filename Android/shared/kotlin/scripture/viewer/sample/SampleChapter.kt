// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

package scripture.viewer.sample

import android.content.res.AssetManager
import scripture.text.ScriptureText
import skip.foundation.Data

/**
 * Psalm 119 of the KJV, as encoded text read by the transpiled core (`ScriptureText(encoded)`): the chapter the demo shows and the
 * tests measure. The files are the core's parity tests' (`Transpile/Tests/ScriptureTextTests/Resources`), made by the host's library,
 * which parses and presents (0.4.0).
 */
object SampleChapter {

    /** Psalm 119 with headings, or with Strong's and morphology markers too. */
    fun psalm119(assets: AssetManager, markers: Boolean = false): ScriptureText =
        decode(bytes(assets, if (markers) "psalm119_markers.ebtx" else "psalm119_default.ebtx"))

    /** An encoded file's bytes. */
    fun bytes(assets: AssetManager, file: String): ByteArray = assets.open(file).use { it.readBytes() }

    /** The decode alone, which is what the benchmark times. */
    fun decode(bytes: ByteArray): ScriptureText = ScriptureText(encoded = Data(platformValue = bytes))
}
