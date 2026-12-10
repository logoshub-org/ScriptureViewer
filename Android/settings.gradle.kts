// SPDX-License-Identifier: Apache-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// The Android scripture viewer (plan D185): a hand-written `TextView` surface under a thin Compose wrapper, over the portable core
// as Kotlin. The core is not copied here: it is what `swift build` of the package at the repository root leaves (a Skip package,
// plan D158), taken in as an included build, so there is one copy of the model and the contract. The build of ScriptureText holds
// every module this project uses: the model (with its reader of encoded text), SkipModel, SkipFoundation and SkipLib.
pluginManagement {
    repositories { google(); mavenCentral(); gradlePluginPortal() }
}
dependencyResolutionManagement {
    repositories { google(); mavenCentral() }
}
rootProject.name = "ScriptureViewerAndroid"

// Skip writes it under a folder named after the package's checkout folder (`scriptureviewer` for a clone named ScriptureViewer), so
// it is looked for rather than named.
val outputs = file("../.build/plugins/outputs")
val core: File = requireNotNull(outputs.listFiles()?.map { it.resolve("ScriptureText/destination/skipstone") }
    ?.firstOrNull { it.resolve("settings.gradle.kts").exists() }) {
    "The Kotlin core is not built: run `swift build --target ScriptureText` (or `swift build`) at the repository root first " +
        "(looked in $outputs)."
}
// Kotlin's incremental compilation goes wrong in the core when a file is transpiled again (it compiles the changed file without the
// rest of its module, which Skip's linked module folders seem to cause), so it is off for this build and the one it includes.
gradle.startParameter.projectProperties = gradle.startParameter.projectProperties + mapOf("kotlin.incremental" to "false")
includeBuild(core) {
    name = "scripture-core"
    dependencySubstitution {
        substitute(module("org.logoshub.scripture:ScriptureText")).using(project(":ScriptureText"))
    }
}

include(":scriptureviewer")
include(":demo")
