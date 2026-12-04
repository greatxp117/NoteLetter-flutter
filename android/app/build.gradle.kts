import java.util.Properties

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Kotlin 2.3 makes `android { kotlinOptions { jvmTarget } }` an error.
kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11)
    }
}

android {
    namespace = "xp.NoteLetter.Flutter"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "xp.NoteLetter.Flutter"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

// `java` is the project's java extension inside this script, so
// `java.util.Properties` does not resolve here: the class is imported above.
val firebaseBomVersion: String = Properties().let { props ->
    project(":firebase_core").projectDir.resolve("gradle.properties").inputStream()
        .use { props.load(it) }
    props.getProperty("FirebaseSDKVersion")
        ?: error("firebase_core names no FirebaseSDKVersion")
}

dependencies {
    // The camera-roll sweep's pre-filter (F-125 S5a, ADR-180): the BUNDLED
    // Latin model. The Play-services variant downloads its model on first
    // use, and §2 forbids the network for the text check.
    implementation("com.google.mlkit:text-recognition:16.0.1")
    // Its uploads (F-125 S5b): run whether or not the app is alive, and
    // re-run when the system stops one.
    implementation("androidx.work:work-runtime-ktx:2.9.1")
    // The home-screen widget (5.100.0, ADR-293) reads the letter with the
    // app's own session: firebase-auth at the BoM FlutterFire's firebase_core
    // asks for, READ from its gradle.properties, so the two resolve one
    // Firebase — the Podfile reads firebase_sdk_version.rb for the same reason.
    implementation(platform("com.google.firebase:firebase-bom:$firebaseBomVersion"))
    implementation("com.google.firebase:firebase-auth")
    testImplementation("junit:junit:4.13.2")
    // android.jar's org.json is a stub on the JVM.
    testImplementation("org.json:json:20240303")
}
