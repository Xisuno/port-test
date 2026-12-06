plugins {
    kotlin("multiplatform")
    kotlin("plugin.serialization")
}

// -PincludeCore=true adds the code imported from osu!droid (core-import/) to the build.
// It is off by default so the IPA job builds while the core is still being ported.
val includeCore = providers.gradleProperty("includeCore").map { it.toBoolean() }.orElse(false)

kotlin {
    listOf(iosArm64(), iosSimulatorArm64()).forEach { target ->
        target.binaries.framework {
            baseName = "OsuCore"
            isStatic = true
        }
    }

    sourceSets {
        commonMain {
            if (includeCore.get()) {
                kotlin.srcDir(rootProject.layout.projectDirectory.dir("core-import"))
            }
            dependencies {
                implementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.10.1")
                implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.8.0")
                implementation("com.squareup.okio:okio:3.10.2")
                implementation("org.jetbrains.kotlinx:atomicfu:0.26.1")
            }
        }
    }
}
