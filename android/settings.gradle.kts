pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.2.1" apply false
    // Legacy Kotlin Gradle Plugin (KGP). Built-in Kotlin is enabled
    // (`android.builtInKotlin=true` — see android/gradle.properties), so no
    // module applies KGP in the default build; it stays on the classpath only so
    // conditional `apply plugin: 'kotlin-android'` fallbacks in vendored /
    // third-party plugins still resolve when a build opts back into the legacy path.
    id("org.jetbrains.kotlin.android") version "2.4.21" apply false
}

include(":app")
