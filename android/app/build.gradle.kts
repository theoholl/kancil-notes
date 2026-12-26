// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The release key comes from environment variables (set by the release
// workflow from the GitHub "release" environment's secrets) or from
// android/key.properties on your own computer, which git ignores:
//
//   storeFile=/home/you/keys/kancil-release.jks
//   storePassword=...
//   keyAlias=kancil
//   keyPassword=...      (optional: the store password is used if missing)
//
// With neither, release builds are signed with the debug key, so
// `flutter run --release` and CI builds keep working without the key.
val keyProperties =
    Properties().apply {
        val file = rootProject.file("key.properties")
        if (file.exists()) file.inputStream().use { load(it) }
    }

fun signingValue(
    environmentName: String,
    propertyName: String,
): String? =
    System.getenv(environmentName)?.takeIf { it.isNotEmpty() }
        ?: keyProperties.getProperty(propertyName)?.takeIf { it.isNotEmpty() }

val releaseStoreFile = signingValue("KANCIL_KEYSTORE_FILE", "storeFile")

android {
    namespace = "org.kancil.kancil"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "org.kancil.kancil"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    lint {
        // The release build's quick lint pass crashes inside lint itself
        // while reading image_picker_android's Java sources (a
        // NoSuchMethodError in its JavaDoc parser), which fails the APK
        // build. Lint can still be run on its own with `gradlew lint`.
        checkReleaseBuilds = false
    }

    signingConfigs {
        if (releaseStoreFile != null) {
            create("release") {
                val password = signingValue("KANCIL_KEYSTORE_PASSWORD", "storePassword")
                storeFile = file(releaseStoreFile)
                storePassword = password
                keyAlias = signingValue("KANCIL_KEY_ALIAS", "keyAlias")
                keyPassword = signingValue("KANCIL_KEY_PASSWORD", "keyPassword") ?: password
            }
        }
    }

    buildTypes {
        release {
            signingConfig =
                signingConfigs.getByName(if (releaseStoreFile != null) "release" else "debug")
        }
    }

    dependenciesInfo {
        // Leaves out the block of dependency data that only Google can
        // read. F-Droid refuses APKs that carry it, and it would make
        // F-Droid's build differ from ours. Play still gets it in the
        // app bundle.
        includeInApk = false
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    // FileProvider, for sharing a note's file. The same version
    // image_picker already brings.
    implementation("androidx.core:core:1.18.0")
}
