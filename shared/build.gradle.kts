plugins {
    kotlin("multiplatform")
    kotlin("plugin.serialization")
}

kotlin {
    // macosArm64 exists only so the shared tests can run natively on a macOS CI runner.
    macosArm64()

    listOf(iosArm64(), iosSimulatorArm64()).forEach { target ->
        target.binaries.framework {
            baseName = "OsuCore"
            isStatic = true
        }
    }

    sourceSets {
        commonTest.dependencies {
            implementation(kotlin("test"))
        }
        commonMain {
            kotlin.srcDir(rootProject.layout.projectDirectory.dir("core-import"))
            dependencies {
                implementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.10.1")
                implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.8.0")
                implementation("com.squareup.okio:okio:3.10.2")
                implementation("org.jetbrains.kotlinx:atomicfu:0.26.1")
            }
        }
    }
}
