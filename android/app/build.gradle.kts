import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

val isReleaseTaskRequested = gradle.startParameter.taskNames.any {
    it.contains("Release", ignoreCase = true)
}

android {
    namespace = "com.example.bank_systm"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.axiondigital.novabank"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                val requiredKeys = listOf("storePassword", "keyPassword", "keyAlias", "storeFile")
                val missingKeys = requiredKeys.filter {
                    keystoreProperties.getProperty(it).isNullOrBlank()
                }
                if (missingKeys.isNotEmpty() && isReleaseTaskRequested) {
                    throw GradleException(
                        "Missing required release signing properties in android/key.properties: ${missingKeys.joinToString(", ")}",
                    )
                }

                val storeFilePath = keystoreProperties.getProperty("storeFile")?.trim()
                if (!storeFilePath.isNullOrBlank()) {
                    val resolvedStoreFile = rootProject.file(storeFilePath)
                    if (isReleaseTaskRequested && !resolvedStoreFile.exists()) {
                        throw GradleException(
                            "Release keystore not found at: ${resolvedStoreFile.absolutePath}",
                        )
                    }
                    storeFile = resolvedStoreFile
                }

                keyAlias = keystoreProperties.getProperty("keyAlias")?.trim()
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storePassword = keystoreProperties.getProperty("storePassword")
            } else if (isReleaseTaskRequested) {
                throw GradleException(
                    "Release signing configuration requires android/key.properties with storePassword, keyPassword, keyAlias, and storeFile.",
                )
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
        }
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
