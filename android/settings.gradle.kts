pluginManagement {
  val flutterSdkPath = run {
    val properties = java.util.Properties()
    file("local.properties").inputStream().use { properties.load(it) }
    val flutterSdkPath = properties.getProperty("flutter.sdk")
    require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
    flutterSdkPath
  }

  includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

  repositories {
    google()
    // Central can rate-limit shared CI egress. Use Google's Cloud Storage
    // Maven Central mirror before falling back to the canonical repository.
    maven { url = uri("https://storage.googleapis.com/maven-central/maven2") }
    gradlePluginPortal()
  }
}

plugins {
  id("dev.flutter.flutter-plugin-loader") version "1.0.0"
  id("com.android.application") version "9.3.3" apply false
  id("com.android.library") version "9.3.3" apply false
  id("com.android.ai-pack") version "9.3.3" apply false
  id("org.jetbrains.kotlin.android") version "2.4.10" apply false
}

include(":app")
include(":libass")

// Play-only AI model packs: APK channels keep the pinned data-download path.
if (providers.gradleProperty("pleazyngPlayAiPacks").orNull == "true") {
  include(":ai_packs:motion_npu")
  include(":ai_packs:motion_tensor")
}

// Set -PplezyGamesEmbedded=false for a build without the native game engine.
if (providers.gradleProperty("plezyGamesEmbedded").orNull != "false" &&
  providers.gradleProperty("pleazyngAutomotiveMedia").orNull != "true"
) {
  include(":moonlight")
  include(":steam")
}
