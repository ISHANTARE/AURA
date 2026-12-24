import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing credentials live in android/key.properties, which is never committed.
// Without that file a release build fails, because Google Play rejects a debug-signed
// bundle and a phone cannot update from one to the real app. To check that a release
// compiles without the key, as CI does, set AURA_ALLOW_DEBUG_SIGNING=true.
val keyPropsFile = rootProject.file("key.properties")
val keyProps = Properties()
val hasReleaseKey = keyPropsFile.exists()
if (hasReleaseKey) {
    keyProps.load(FileInputStream(keyPropsFile))
}
val allowDebugSigning = providers.environmentVariable("AURA_ALLOW_DEBUG_SIGNING").orNull == "true"

if (!hasReleaseKey && !allowDebugSigning) {
    gradle.taskGraph.whenReady {
        val packagesRelease = allTasks.any {
            it.project == project && it.name in setOf("packageRelease", "packageReleaseBundle")
        }
        if (packagesRelease) {
            throw GradleException(
                "No release signing key. Copy android/key.properties.example to " +
                    "android/key.properties and fill it in. See docs/play-store-release.md."
            )
        }
    }
}

android {
    namespace = "com.aura.aura"
    compileSdk = 36
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "com.aura.aura"
        minSdk = 26
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    packaging {
        // ML Kit brings a library for 32-bit x86, which Flutter does not support.
        // With it, Google Play would offer AURA to phones where it cannot start.
        jniLibs.excludes += "lib/x86/**"
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                keyAlias     = keyProps["keyAlias"]     as String
                keyPassword  = keyProps["keyPassword"]  as String
                storeFile    = file(keyProps["storeFile"] as String)
                storePassword = keyProps["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            // Without a key this is only reached with AURA_ALLOW_DEBUG_SIGNING (see above).
            signingConfig = if (hasReleaseKey)
                signingConfigs.getByName("release")
            else
                signingConfigs.getByName("debug")

            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

dependencies {
    implementation("androidx.core:core-ktx:1.12.0")
    testImplementation("junit:junit:4.13.2")
    // Android's own version does nothing outside a phone.
    testImplementation("org.json:json:20240303")
}

flutter {
    source = "../.."
}
