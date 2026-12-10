// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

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
