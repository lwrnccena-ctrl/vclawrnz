plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

// Firebase switches on only when google-services.json is in this folder, so the project builds without it too.
if (file("google-services.json").exists()) apply(plugin = "com.google.gms.google-services")

android {
    namespace = "com.vclwrnz.tongitstv"
    compileSdk = 34

    defaultConfig {
        applicationId = "com.vclwrnz.tongitstv"
        minSdk = 24
        targetSdk = 34
        versionCode = 127
        versionName = "7.57"
        // Where the online server lives (set serverUrl in gradle.properties, e.g. wss://tongits-xxxx.a.run.app/ws)
        buildConfigField("String", "SERVER_URL", "\"${project.findProperty("serverUrl") ?: "wss://YOUR-SERVER/ws"}\"")
    }

    // 1. Differentiate Mobile vs. Lightweight Android TV
    flavorDimensions += "device"
    productFlavors {
        create("mobile") {
            dimension = "device"
            buildConfigField("boolean", "IS_TV", "false")
        }
        create("tv") {
            dimension = "device"
            buildConfigField("boolean", "IS_TV", "true")
            // Language filter only. Density filters removed because they
            // stripped anydpi/nodpi resources and broke processTvReleaseResources.
            resourceConfigurations += listOf("en")
        }
    }

    // 2. Split by CPU Architecture
    splits {
        abi {
            isEnable = true
            reset()
            include("arm64-v8a", "armeabi-v7a")
            isUniversalApk = true
        }
    }

    // 3. Clean file naming
    applicationVariants.all {
        val variant = this
        variant.outputs
            .map { it as com.android.build.gradle.internal.api.BaseVariantOutputImpl }
            .forEach { output ->
                val abi = output.getFilter("ABI") ?: "universal"
                output.outputFileName = "TongitsTV-v${variant.versionName}-${variant.flavorName}-${abi}.apk"
            }
    }

    signingConfigs {
        create("release") {
            val ksPath = System.getenv("KEYSTORE_PATH")
            if (ksPath != null) {
                storeFile = file(ksPath)
                storePassword = System.getenv("KEYSTORE_PASSWORD")
                keyAlias = System.getenv("KEY_ALIAS")
                keyPassword = System.getenv("KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            // Shrinks code & removes unused resources for a much lighter APK
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            signingConfig = if (System.getenv("KEYSTORE_PATH") != null) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }

    lint { checkReleaseBuilds = false }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
    buildFeatures {
        compose = true
        buildConfig = true // Enables BuildConfig.IS_TV in Kotlin
    }
}

dependencies {
    implementation(platform("androidx.compose:compose-bom:2024.06.00"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.activity:activity-compose:1.9.0")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.8.3")
    implementation("androidx.core:core-ktx:1.13.1")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.8.1")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")   // online play (WebSocket)
    implementation("androidx.profileinstaller:profileinstaller:1.3.1")   // installs the baseline profile
    // Google sign-in and cloud save are in the phone build only; the TV build stays lean without them.
    "mobileImplementation"(platform("com.google.firebase:firebase-bom:33.1.2"))
    "mobileImplementation"("com.google.firebase:firebase-auth")        // sign in with Google
    "mobileImplementation"("com.google.firebase:firebase-firestore")   // the saved game
    "mobileImplementation"("androidx.credentials:credentials:1.3.0")
    "mobileImplementation"("androidx.credentials:credentials-play-services-auth:1.3.0")
    "mobileImplementation"("com.google.android.libraries.identity.googleid:googleid:1.1.1")
}
