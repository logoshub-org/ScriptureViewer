// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at https://www.apache.org/licenses/LICENSE-2.0

package scripture.viewer.demo

import android.os.Bundle
import android.util.Log
import androidx.activity.ComponentActivity
import scripture.viewer.sample.SampleChapter

/**
 * Times the transpiled core reading encoded text (0.4.0: the host's library parses and presents; the package reads its bytes):
 * Psalm 119, plain and with Strong's and morphology markers, and the Fourfold Gospel's Matthew 1 (a commentary with notes).
 * Run the release build, since a debug build is several times slower:
 *
 *     ./gradlew :demo:installRelease
 *     adb shell am start -n scripture.viewer.demo/.DecodeBenchmark [--ei runs 12] [--ei seconds 10]
 *     adb logcat -s ScriptureViewerMeasure
 *
 * The first time of each line is a first decode in the process (code not yet compiled); the rest are warm. With `seconds`, it then
 * goes on decoding for that long, for a profiler to watch.
 */
class DecodeBenchmark : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val runs = intent.getIntExtra("runs", 12)
        val seconds = intent.getIntExtra("seconds", 0)
        val files = listOf("psalm119_default.ebtx", "psalm119_markers.ebtx", "tfg_matt1.ebtx")
        val bytes = files.map { SampleChapter.bytes(assets, it) }
        Thread {
            for ((file, data) in files.zip(bytes)) {
                val times = ArrayList<Long>()
                repeat(runs) {
                    val start = System.nanoTime()
                    SampleChapter.decode(data)
                    times.add((System.nanoTime() - start) / 1_000)
                }
                val warm = times.drop(runs / 2).sorted()
                Log.i("ScriptureViewerMeasure", "decode $file (${data.size} bytes): first ${times.first()} µs, " +
                        "warm median ${warm[warm.size / 2]} µs; all $times")
            }
            val until = System.nanoTime() + seconds * 1_000_000_000L
            while (System.nanoTime() < until) SampleChapter.decode(bytes[0])
            Log.i("ScriptureViewerMeasure", "decode benchmark done")
        }.start()
    }
}
