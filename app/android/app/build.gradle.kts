import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing: the first properties file found of ADROP_ANDROID_SIGNING,
// app/android/key.properties and ~/.local/share/adrop/android/signing.properties
// (storeFile relative to that file, storePassword, keyAlias, keyPassword; none
// of them in git); with none the debug key as before. An update installs only
// over an APK signed with the same key, so switching keys means reinstalling
// the app once (STATUS.md, «Обновления»).
val keyFile: File? = listOfNotNull(
    System.getenv("ADROP_ANDROID_SIGNING")?.takeIf { it.isNotEmpty() }?.let { File(it) },
    rootProject.file("key.properties"),
    File(System.getProperty("user.home"), ".local/share/adrop/android/signing.properties"),
).firstOrNull { it.isFile }
val keyProperties = Properties().apply {
    keyFile?.inputStream()?.use { load(it) }
}

android {
    namespace = "com.adrop.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // The app it replaces had this id too: it updates in place only if
        // signed with the same key, otherwise the old one is removed first.
        applicationId = "com.adrop"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // MediaStore Downloads (received files) needs Android 10.
        minSdk = 29
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (!keyProperties.isEmpty) {
            create("release") {
                storeFile = keyFile!!.parentFile.resolve(keyProperties.getProperty("storeFile"))
                storePassword = keyProperties.getProperty("storePassword")
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (keyProperties.isEmpty) "debug" else "release")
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

dependencies {
    // The Go core, built by scripts/build-core.sh android.
    implementation(files("libs/core.aar"))
}

// The release APK is arm64 only, like the core (scripts/build-core.sh). A
// plugin's own libraries for other ABIs would make Android pick one of them
// and miss libflutter and the core.
androidComponents {
    onVariants(selector().withBuildType("release")) { variant ->
        variant.packaging.jniLibs.excludes.addAll(listOf("lib/armeabi-v7a/**", "lib/x86/**", "lib/x86_64/**"))
    }
}
