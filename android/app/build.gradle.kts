import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Only the release workflow has android/key.properties. Its builds are the ones
// people download, so they get the public app ID and the release key. A build made
// without it keeps the development ID and the debug key, and installs beside them.
val releaseSigning = rootProject.file("key.properties").takeIf { it.exists() }?.let { file ->
    Properties().apply { file.inputStream().use { load(it) } }
}

android {
    namespace = "dev.local.finance_app"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Never change the public ID once a release is out: phones would treat the
        // next one as a different app, with none of the records.
        applicationId = if (releaseSigning == null) "dev.local.finance_app" else "com.kanakupulla.app"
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

    packaging {
        // Compressed, native code halves the download. Android unpacks it once, when
        // the app is installed, for that phone's type only.
        jniLibs.useLegacyPackaging = true
        // Tables for post-quantum signatures, from the library that opens PDFs with a
        // password. PDFs don't use them and they add 5 MB.
        resources.excludes += "org/bouncycastle/pqc/**/*.properties"
    }

    signingConfigs {
        releaseSigning?.let { signing ->
            create("release") {
                storeFile = file(signing.getProperty("storeFile"))
                storeType = "PKCS12"
                storePassword = signing.getProperty("password")
                keyPassword = signing.getProperty("password")
                keyAlias = signing.getProperty("alias")
            }
        }
    }

    buildTypes {
        release {
            proguardFiles("proguard-rules.pro")
            signingConfig = signingConfigs.getByName(if (releaseSigning == null) "debug" else "release")
        }
    }
}

// Flutter leaves emulator code out of its own files but not out of the plugins'.
val targetPlatforms = (findProperty("target-platform") as String?)?.split(",")
if (targetPlatforms != null && "android-x64" !in targetPlatforms) {
    androidComponents.onVariants(androidComponents.selector().withBuildType("release")) {
        it.packaging.jniLibs.excludes.add("lib/x86_64/**")
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20180813")
    implementation("com.tom-roush:pdfbox-android:2.0.27.0")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}

flutter {
    source = "../.."
}
