// SPDX-License-Identifier: MPL-2.0
// Copyright (C) 2026 Logos Hub Ltd
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
//
// The viewer as an Android library: the composable, the view under it, and the contract (`scripture.viewer`), over eBiblia's text
// model. Published as org.logoshub:scriptureviewer, a Maven folder (`./gradlew :scriptureviewer:publishReleasePublicationToReleaseRepository
// -PscriptureViewerVersion=…` writes it to build/maven), which a release zips.
plugins {
    id("com.android.library")
    id("org.jetbrains.kotlin.plugin.compose")
    id("maven-publish")
}

val scriptureViewerVersion = (findProperty("scriptureViewerVersion") as String?) ?: "0.0.0-local"
val ebibliaVersion = providers.gradleProperty("ebibliaVersion").get()

android {
    namespace = "scripture.viewer"
    compileSdk = 37
    defaultConfig {
        minSdk = 28
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }
    buildFeatures { compose = true }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    // Psalm 119 of the KJV as eBiblia's text JSON, from the iOS tests' fixtures (Tests/ScriptureViewerTests/Fixtures).
    sourceSets {
        // The licence travels inside the library.
        named("main") { resources.directories.add(layout.buildDirectory.dir("generated/licences").get().asFile.path) }
        named("androidTest") {
            assets.directories.add("../../Tests/ScriptureViewerTests/Fixtures")
            kotlin.directories.add("../shared/kotlin")
        }
    }
    publishing { singleVariant("release") { withSourcesJar() } }
}

val copyLicences by tasks.registering(Copy::class) {
    from(rootProject.file("../LICENSE"), rootProject.file("../NOTICE"))
    into(layout.buildDirectory.dir("generated/licences/META-INF/scripture.viewer"))
}
tasks.matching { it.name.startsWith("process") && it.name.endsWith("JavaRes") }.configureEach { dependsOn(copyLicences) }
tasks.matching { it.name.endsWith("SourcesJar") || it.name.startsWith("extract") }.configureEach { mustRunAfter(copyLicences) }

tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinJvmCompile>().configureEach {
    compilerOptions { jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17 }
}

dependencies {
    // The text model, its rules and the style sheet; in the API, as the viewer takes and reports its types.
    api("org.logoshub:ebiblia:$ebibliaVersion")
    implementation(platform("androidx.compose:compose-bom:2026.05.01"))
    api("androidx.compose.runtime:runtime")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.core:core:1.18.0")

    // The contract's rules that need no view (the controller, the bar rule), on this computer's JVM.
    testImplementation("junit:junit:4.13.2")

    androidTestImplementation("androidx.compose.ui:ui-test-junit4")
    androidTestImplementation("androidx.compose.foundation:foundation")
    androidTestImplementation("androidx.test.ext:junit:1.3.0")
    androidTestImplementation("androidx.test:runner:1.7.0")
    // Compose's test library asks for an Espresso that does not start on Android 16 and later.
    androidTestImplementation("androidx.test.espresso:espresso-core:3.7.0")
    androidTestImplementation("androidx.test.uiautomator:uiautomator:2.3.0")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
}

afterEvaluate {
    publishing {
        publications {
            register<MavenPublication>("release") {
                from(components["release"])
                groupId = "org.logoshub"
                artifactId = "scriptureviewer"
                version = scriptureViewerVersion
                pom {
                    name.set("ScriptureViewer for Android")
                    description.set("A scrollable, selectable scripture text view for Compose, over eBiblia's text model.")
                    licenses {
                        license { name.set("MPL-2.0"); url.set("https://www.mozilla.org/MPL/2.0/") }
                    }
                }
            }
        }
        repositories { maven { name = "release"; url = uri(rootProject.layout.buildDirectory.dir("maven")) } }
    }
}
