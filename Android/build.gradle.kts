// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// The Android Gradle plugin (9.2.0, with Kotlin built in) and Kotlin's Compose plugin (2.3.0) are the ones PocketSword's Android app
// builds with, as long as its shared code goes through Skip, whose generated projects use them.
plugins {
    id("com.android.library") version "9.2.0" apply false
    id("com.android.application") version "9.2.0" apply false
    id("org.jetbrains.kotlin.plugin.compose") version "2.3.0" apply false
}
