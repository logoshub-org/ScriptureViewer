// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
//
// The Android scripture viewer (plan D185): a hand-written `TextView` surface under a thin Compose wrapper, over eBiblia's text model
// (`EbScriptureText`, its rules and the style sheet, from eBiblia's Android library). The contract a host talks to (`scripture.viewer`)
// is written here in Kotlin, from the Swift (0.7.0; until 0.6.0 Skip transpiled the model and the contract from the Swift package).
pluginManagement {
    repositories { google(); mavenCentral(); gradlePluginPortal() }
}
dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
        // eBiblia's Android library (org.logoshub:ebiblia), from the local Maven folder tools/fetch-ebiblia.sh fills from its release,
        // with a checksum. The version is in gradle.properties (ebibliaVersion) and the script.
        val ebiblia = providers.gradleProperty("ebibliaVersion").get()
        maven { url = uri(System.getProperty("user.home") + "/.cache/scriptureviewer/ebiblia-$ebiblia/maven") }
    }
}
rootProject.name = "ScriptureViewerAndroid"

include(":scriptureviewer")
include(":demo")
