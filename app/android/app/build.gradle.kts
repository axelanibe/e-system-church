import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    // Notifications push FCM : applique `google-services.json`
    // (projet Firebase `e-system-church`, paquet
    // `ci.esystemchurch.esystem_church`).
    id("com.google.gms.google-services")
}

// Signature de publication Play Store (AAB) : lue dans
// `android/key.properties` quand le fichier existe (construit
// par le workflow AAB depuis les secrets GitHub). Sans lui,
// la construction locale garde la signature debug.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "ci.esystemchurch.esystem_church"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "ci.esystemchurch.esystem_church"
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
        // Nom affiché (AndroidManifest.xml, ${appLabel}) : la flavor
        // `demo` le surcharge par « e-System Church Démo ».
        manifestPlaceholders["appLabel"] = "e-System Church"
    }

    flavorDimensions += "app"

    productFlavors {
        // Application réelle : `flutter build apk --flavor prod`.
        create("prod") {
            dimension = "app"
        }
        // Version démo (données fictives, `lib/main_demo.dart`) :
        // s'installe À CÔTÉ de la vraie appli (suffixe `.demo`).
        // `flutter build apk --flavor demo -t lib/main_demo.dart`.
        create("demo") {
            dimension = "app"
            applicationIdSuffix = ".demo"
            versionNameSuffix = "-demo"
            manifestPlaceholders["appLabel"] = "e-System Church Démo"
        }
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            // Chemin relatif à la racine du projet Android
            // (app/android/), pas au module :app (app/android/app/).
            storeFile = keystoreProperties["storeFile"]?.let { rootProject.file(it) }
            storePassword = keystoreProperties["storePassword"] as String?
        }
    }

    buildTypes {
        release {
            // Avec key.properties : signature de publication.
            // Sans lui : signature debug, comme avant.
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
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
    // Google Cast sender, Chromecast et Android TV.
    // Récepteur média par défaut, aucun identifiant Cast personnalisé.
    implementation("androidx.appcompat:appcompat:1.7.1")
    implementation("androidx.mediarouter:mediarouter:1.8.1")
    implementation("com.google.android.gms:play-services-cast-framework:22.3.1")
    // Géofence Bienvenue native consentie.
    implementation("com.google.android.gms:play-services-location:21.3.0")
}
