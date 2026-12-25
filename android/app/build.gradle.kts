import com.android.build.api.artifact.SingleArtifact
import java.io.FileInputStream
import java.net.URL
import java.util.Base64
import java.util.Properties
import java.util.UUID
import java.util.zip.ZipFile
import javax.inject.Inject
import org.gradle.api.DefaultTask
import org.gradle.api.artifacts.ProjectDependency
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.file.RegularFileProperty
import org.gradle.api.file.RelativePath
import org.gradle.api.provider.Property
import org.gradle.api.tasks.CacheableTask
import org.gradle.api.tasks.Input
import org.gradle.api.tasks.InputDirectory
import org.gradle.api.tasks.InputFile
import org.gradle.api.tasks.InputFiles
import org.gradle.api.tasks.OutputDirectory
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.Sync
import org.gradle.api.tasks.TaskAction
import org.gradle.process.ExecOperations
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
  id("com.android.application")
  id("kotlin-android")
  // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
  id("dev.flutter.flutter-gradle-plugin")
}

// Transform AGP's merged asset artifact, never mutate Flutter's cached output.
@CacheableTask
abstract class PrepareAndroidPackageAssets : DefaultTask() {
  @get:InputDirectory
  @get:PathSensitive(PathSensitivity.RELATIVE)
  abstract val mergedAssets: DirectoryProperty

  @get:OutputDirectory abstract val packagedAssets: DirectoryProperty

  @get:InputFile
  @get:PathSensitive(PathSensitivity.RELATIVE)
  abstract val script: RegularFileProperty

  @get:InputFiles
  @get:PathSensitive(PathSensitivity.RELATIVE)
  abstract val supportFiles: ConfigurableFileCollection

  @get:Input abstract val automotive: Property<Boolean>

  @get:Input abstract val nativeValidation: Property<Boolean>

  @get:Input abstract val python: Property<String>

  @get:Inject abstract val execOperations: ExecOperations

  @TaskAction fun prepare() {
    execOperations.exec {
      commandLine(
        buildList {
          addAll(
            listOf(
              python.get(),
              script.get().asFile.absolutePath,
              "assets",
              "--input",
              mergedAssets.get().asFile.absolutePath,
              "--output",
              packagedAssets.get().asFile.absolutePath
            )
          )
          if (automotive.get()) add("--automotive")
          if (nativeValidation.get()) add("--native-validation")
        }
      )
    }
  }
}

apply(from = rootProject.file("gradle/native-artifacts.gradle.kts"))

// Flutter's ABI split only filters lib/, not ordinary assets. Sideload release
// jobs build each target separately; AAB/universal jobs keep the union.
val androidTargetAbi = mapOf(
  "android-arm" to "armeabi-v7a",
  "android-arm64" to "arm64-v8a",
  "android-x64" to "x86_64"
)
val androidPackageAbis = providers.gradleProperty("target-platform").orNull
  ?.split(',')?.map { platform ->
    androidTargetAbi[platform.trim()]
      ?: throw GradleException("Unsupported Android target platform: $platform")
  }?.toSet() ?: androidTargetAbi.values.toSet()
if (androidPackageAbis.isEmpty()) throw GradleException("Android package needs at least one ABI")
val automotiveMediaBuild = providers.gradleProperty("pleazyngAutomotiveMedia")
  .map { it.toBooleanStrict() }.getOrElse(false)
val amazonTabletBuild = providers.gradleProperty("pleazyngAmazonTablet")
  .map { it.toBooleanStrict() }.getOrElse(false)
val playAiPacksBuild = providers.gradleProperty("pleazyngPlayAiPacks")
  .map { it.toBooleanStrict() }.getOrElse(false)
if (playAiPacksBuild && (automotiveMediaBuild || amazonTabletBuild)) {
  throw GradleException("Play AI model packs are supported only by the Google Play AAB profile")
}
if (automotiveMediaBuild && amazonTabletBuild) {
  throw GradleException("Amazon Tablet and Automotive package profiles cannot be combined")
}
val androidProfileFile = rootProject.file("automotive-package-profile.json")

@Suppress("UNCHECKED_CAST")
val automotiveProfile = groovy.json.JsonSlurper().parse(androidProfileFile) as Map<String, Any?>
if (automotiveProfile["schemaVersion"] != 1) throw GradleException("Unsupported Automotive package profile")

@Suppress("UNCHECKED_CAST")
val automotiveExcludedPlugins = (automotiveProfile["excludedPlugins"] as List<String>).toSet()
val packageProfileScript = rootProject.file("../scripts/packaging/android_package_profile.py")
val packageProfilePython = if (System.getProperty("os.name").lowercase().contains("windows")) "python" else "python3"
val dartDefines = providers.gradleProperty("dart-defines").orNull?.split(',')?.filter { it.isNotBlank() }
  ?.map { String(Base64.getDecoder().decode(it), Charsets.UTF_8) }.orEmpty()
val automotiveDartDefines = dartDefines.filter { it.startsWith("PLEAZYNG_AUTOMOTIVE_MEDIA=") }
if (automotiveDartDefines.size > 1) throw GradleException("Duplicate Automotive Media Dart profile definitions")
val dartAutomotiveMedia = automotiveDartDefines.singleOrNull() == automotiveProfile["dartDefine"]
val automotiveEntryPoint = providers.gradleProperty("target").orNull?.replace('\\', '/')
  ?.endsWith(automotiveProfile["entryPoint"] as String) == true
if (automotiveMediaBuild != dartAutomotiveMedia || automotiveMediaBuild != automotiveEntryPoint) {
  throw GradleException(
    "Automotive Music needs the paired native profile, lib/main_automotive.dart and " +
      "PLEAZYNG_AUTOMOTIVE_MEDIA=true. Use scripts/build_automotive_music.sh."
  )
}

if (automotiveMediaBuild) {
  // Flutter still generates its complete registrant. Compile a filtered copy
  // from build/ and remove exactly the matching native project dependencies.
  // Audio, source adapters, downloads, authentication and purchase plugins stay.
  configurations.configureEach {
    withDependencies {
      removeAll { it is ProjectDependency && it.name in automotiveExcludedPlugins }
    }
  }
  val filteredRegistrant = layout.buildDirectory.file("generated/automotivePlugins/GeneratedPluginRegistrant.java")
  val prepareRegistrant = tasks.register<Exec>("prepareAutomotivePluginRegistrant") {
    val original = file("src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java")
    inputs.files(
      original,
      androidProfileFile,
      packageProfileScript,
      rootProject.file("../scripts/packaging/native_flutter_assets.py"),
      rootProject.file("../scripts/apple/optimize_ios_bundle.py")
    )
    outputs.file(filteredRegistrant)
    commandLine(
      packageProfilePython,
      packageProfileScript.absolutePath,
      "registrant",
      "--input",
      original.absolutePath,
      "--output",
      filteredRegistrant.get().asFile.absolutePath
    )
  }
  // The new Android DSL source directory type no longer exposes the legacy
  // PatternFilterable API. Exclude the unfiltered generated source at the Java
  // compile task boundary, then compile the profile-filtered copy below.
  tasks.withType<org.gradle.api.tasks.compile.JavaCompile>().configureEach {
    exclude("io/flutter/plugins/GeneratedPluginRegistrant.java")
  }
  tasks.matching { it.name.startsWith("compile") && (it.name.endsWith("JavaWithJavac") || it.name.endsWith("Kotlin")) }
    .configureEach { dependsOn(prepareRegistrant) }
}

// The native-only instrumentation host does not run Dart's packed-font loader.
// Keep its original font in the test APK, without restoring a raw production
// asset or duplicating the checked-in font source.
val subtitleGeometryTestAssetsDir = layout.buildDirectory.dir("generated/subtitleGeometryTestAssets")
val prepareSubtitleGeometryTestAssets by tasks.registering(Sync::class) {
  from(rootProject.file("../assets/go-noto-current-regular.ttf")) {
    into("fonts")
  }
  into(subtitleGeometryTestAssetsDir)
}

@Suppress("UNCHECKED_CAST")
val verifySha256 = extra["verifySha256"] as (File, String, String) -> Unit

@Suppress("UNCHECKED_CAST")
val promoteDirectory = extra["promoteDirectory"] as (File, File) -> Unit

// mpv-build's mpv-android library (libmpv, FFmpeg, libc++ and the JNI glue
// with its Kotlin API, package com.edde746.mpv, one AAR), pinned in the
// repo-root mpv-build.lock.json: its key is the version, its sha256 the one
// Gradle's dependency verification checks (gradle/verification-metadata.xml,
// which scripts/set_native_revision.sh writes with the lock). Gradle fetches it
// from the GitHub release through an Ivy repository: no metadata, no
// authentication. The repository is this project's, not settings': every
// project here declares its own (root allprojects, the Flutter plugin), and
// Gradle then ignores the settings' repositories.
val mpvLockFile = rootProject.file("../mpv-build.lock.json")

@Suppress("UNCHECKED_CAST")
val mpvLock = groovy.json.JsonSlurper().parse(mpvLockFile) as Map<String, Any?>
val mpvAndroid = run {
  @Suppress("UNCHECKED_CAST")
  ((mpvLock["artifacts"] as? Map<String, Any?>)?.get("android") as? Map<String, Any?>)
    ?: throw GradleException("$mpvLockFile has no android group; run scripts/set_native_revision.sh")
}

@Suppress("UNCHECKED_CAST")
val mpvAar = mpvAndroid["aar"] as? Map<String, String>
  ?: throw GradleException("$mpvLockFile artifacts.android has no aar; run scripts/set_native_revision.sh")

@Suppress("UNCHECKED_CAST")
val androidPackageReceipt = (
  (
    (mpvLock["nativePackages"] as? Map<String, Any?>)
      ?.get("android") as? Map<String, Any?>
    )?.get("aar") as? Map<String, Any?>
  )
  ?: throw GradleException("$mpvLockFile has no nativePackages.android.aar receipt; refresh the MPV lock")

@Suppress("UNCHECKED_CAST")
val androidFelCapabilities = androidPackageReceipt["capabilities"] as? Map<String, Any?>
  ?: throw GradleException("$mpvLockFile nativePackages.android.aar has no capability receipt")
if (androidPackageReceipt["asset"] != mpvAar["asset"] ||
  androidPackageReceipt["checksum"] != mpvAar["checksum"] ||
  androidFelCapabilities["inspectionSchema"] != 5 ||
  androidFelCapabilities["felEngineId"] != "plezyng-dv-fel-v1" ||
  androidFelCapabilities["artifactSha256"] != mpvAar["checksum"]
) {
  throw GradleException("$mpvLockFile Android AAR FEL receipt does not match the locked asset and checksum")
}
val mpvVerificationFile = rootProject.file("gradle/verification-metadata.xml")
val allMpvAbis = listOf("arm64-v8a", "armeabi-v7a", "x86", "x86_64")
val requestedFelAbis = providers.gradleProperty("plezyngFelAbis").orNull?.split(',')?.map(String::trim)
  ?.also { abis ->
    if (abis.isEmpty() || abis.any { it !in allMpvAbis } || abis.distinct().size != abis.size) {
      throw GradleException("plezyngFelAbis must be a comma-separated subset of ${allMpvAbis.joinToString()}")
    }
  }
val mpvAbis = requestedFelAbis ?: allMpvAbis
val requestedMilkRustAbis = providers.gradleProperty("pleazyngMilkRustAbis").orNull?.split(',')?.map(String::trim)
  ?.also { abis ->
    if (abis.isEmpty() || abis.any { it !in allMpvAbis } || abis.distinct().size != abis.size) {
      throw GradleException("pleazyngMilkRustAbis must be a comma-separated subset of ${allMpvAbis.joinToString()}")
    }
  }
val milkRustAbis = requestedMilkRustAbis ?: mpvAbis
if (!mpvVerificationFile.readText().contains("<sha256 value=\"${mpvAar.getValue("checksum")}\"")) {
  throw GradleException(
    "$mpvVerificationFile doesn't check mpv-android against $mpvLockFile's sha256; run scripts/set_native_revision.sh"
  )
}
repositories {
  exclusiveContent {
    forRepository {
      ivy {
        name = "mpv-build"
        url = uri(mpvAndroid.getValue("assetBase") as String)
        patternLayout { artifact("[artifact]-[revision].[ext]") }
        metadataSources { artifact() }
      }
    }
    filter { includeModule("edde746", "mpv-android") }
  }
}
// A locally built FEL AAR is selected only by an explicit Gradle property and
// a matching SHA-256. The Android app and Media3 share FFmpeg from this same
// archive, so swapping only libmpv cannot accidentally create an ABI split.
val felAarPath = providers.gradleProperty("plezyngFelAar").orNull
val felAarSha256 = providers.gradleProperty("plezyngFelAarSha256").orNull
if (requestedFelAbis != null && felAarPath == null) {
  throw GradleException("plezyngFelAbis requires an experimental FEL AAR")
}
if ((felAarPath == null) != (felAarSha256 == null)) {
  throw GradleException("Set both -PplezyngFelAar and -PplezyngFelAarSha256 for an experimental FEL build")
}
val felAarFile = felAarPath?.let { path ->
  val file = File(path).canonicalFile
  if (!file.isFile || file.extension != "aar") {
    throw GradleException("plezyngFelAar must name an existing .aar file: $file")
  }
  if (felAarSha256?.matches(Regex("[0-9a-fA-F]{64}")) != true) {
    throw GradleException("plezyngFelAarSha256 must be 64 hexadecimal digits")
  }
  verifySha256(file, felAarSha256, "experimental FEL AAR")
  val requiredEntries = buildSet {
    add("AndroidManifest.xml")
    add("classes.jar")
    add("META-INF/plezyng-dv-engine.json")
    for (abi in mpvAbis) {
      add("jni/$abi/libplayer.so")
      add("jni/$abi/libmpv.so")
      add("jni/$abi/libavcodec.so")
      add("jni/$abi/libavfilter.so")
      add("jni/$abi/libavformat.so")
      add("jni/$abi/libavutil.so")
      add("jni/$abi/libswscale.so")
      add("jni/$abi/libswresample.so")
      add("jni/$abi/libc++_shared.so")
    }
  }
  ZipFile(file).use { archive ->
    val missing = requiredEntries.filter { archive.getEntry(it) == null }
    if (missing.isNotEmpty()) {
      throw GradleException("Experimental FEL AAR is missing required player/Media3 ABI files: ${missing.joinToString()}")
    }
    val metadata = archive.getInputStream(archive.getEntry("META-INF/plezyng-dv-engine.json")).bufferedReader().use {
      groovy.json.JsonSlurper().parseText(it.readText()) as? Map<*, *>
    } ?: throw GradleException("Experimental FEL AAR has invalid engine metadata")
    if ((metadata["schema_version"] != 1 && metadata["schema_version"] != 2) ||
      metadata["engine_id"] != "plezyng-dv-fel-v1" ||
      metadata["ffmpeg_headers"] != "META-INF/plezyng-dv/ffmpeg-headers/"
    ) {
      throw GradleException("Experimental FEL AAR metadata does not describe the paired engine and its matching FFmpeg headers")
    }
    val declaredAbis = (metadata["abis"] as? List<*>)?.filterIsInstance<String>()?.sorted()
    if (declaredAbis == null || !declaredAbis.containsAll(mpvAbis)) {
      throw GradleException("Experimental FEL AAR metadata does not cover requested app ABIs: ${mpvAbis.joinToString()}")
    }
    val headerPrefix = metadata["ffmpeg_headers"] as String
    val headerEntries = archive.entries().asSequence().map { it.name }
      .filter { it.startsWith(headerPrefix) && !it.endsWith("/") }.toSet()
    val headerRoots = if (metadata["schema_version"] == 2) mpvAbis.map { "$headerPrefix$it/" } else listOf(headerPrefix)
    val requiredHeaders = headerRoots.flatMap { root ->
      listOf(
        "${root}libavcodec/avcodec.h",
        "${root}libavcodec/mediacodec.h",
        "${root}libavcodec/jni.h",
        "${root}libavutil/avconfig.h",
        "${root}libavutil/channel_layout.h",
        "${root}libswresample/swresample.h"
      )
    }.toSet()
    if (!headerEntries.containsAll(requiredHeaders)) {
      throw GradleException("Experimental FEL AAR is missing FFmpeg headers required by the shared Media3 bridge: ${(requiredHeaders - headerEntries).joinToString()}")
    }
  }
  file
}
// Preserve the newer generic local-AAR override already used by main. The
// FEL-specific override below adds metadata, shared-header and ABI checks.
val experimentalMpvAarPath = providers.gradleProperty("plezyExperimentalMpvAar").orNull
val experimentalMpvAarSha256 = providers.gradleProperty("plezyExperimentalMpvAarSha256").orNull
val experimentalMpvAar = when {
  experimentalMpvAarPath == null && experimentalMpvAarSha256 == null -> null
  experimentalMpvAarPath == null || experimentalMpvAarSha256 == null -> throw GradleException(
    "plezyExperimentalMpvAar and plezyExperimentalMpvAarSha256 must be supplied together"
  )
  else -> {
    if (!experimentalMpvAarSha256.matches(Regex("[0-9a-fA-F]{64}"))) {
      throw GradleException("plezyExperimentalMpvAarSha256 must be a 64-character SHA-256")
    }
    val file = project.file(experimentalMpvAarPath).canonicalFile
    if (!file.isFile) throw GradleException("Experimental mpv AAR does not exist: ${file.absolutePath}")
    verifySha256(file, experimentalMpvAarSha256.lowercase(), "experimental mpv-android AAR")
    file
  }
}
if (felAarPath != null && experimentalMpvAar != null) {
  throw GradleException("Choose either plezyngFelAar or plezyExperimentalMpvAar, not both")
}

// A local AAR must be wrapped as a Gradle file collection. Passing File
// directly is not valid dependency notation in the Kotlin DSL; the published
// Ivy module remains a coordinate as before.
val verifiedAndroidMpvAar = providers.environmentVariable("PLEAZYNG_ANDROID_MPV_AAR").orNull
  ?.takeIf(String::isNotBlank)
  ?.let { path ->
    val file = File(path).canonicalFile
    if (!file.isFile || file.name != mpvAar.getValue("asset")) {
      throw GradleException("PLEAZYNG_ANDROID_MPV_AAR must name the pinned AAR ${mpvAar.getValue("asset")}")
    }
    verifySha256(file, mpvAar.getValue("checksum"), "pinned Android mpv AAR")
    file
  }
val selectedLocalMpvAar = felAarFile ?: experimentalMpvAar ?: verifiedAndroidMpvAar
val mpvAarDependency: Any = selectedLocalMpvAar?.let { files(it) }
  ?: "edde746:mpv-android:${mpvAar.getValue("key")}@aar"
val mpvAarDependencyLabel = selectedLocalMpvAar?.absolutePath ?: mpvAarDependency.toString()

// The AAR's native libraries this build reads itself: the FFmpeg libraries the
// Media3 adapter links (CMake then packages those same bytes), and the libc++
// runtime libmpv was linked against, packaged at PROJECT scope below so it
// deterministically wins the merge over any older copy.
val mpvAarNatives = configurations.create("mpvAarNatives") {
  isCanBeConsumed = false
}
val mpvNativeDir = layout.buildDirectory.dir("mpv-android").get().asFile
val qairtSdkRoot = providers.environmentVariable("QAIRT_SDK_ROOT").orNull
  ?.takeIf(String::isNotBlank)
  ?.let { File(it) }
val androidAnvilContextsRoot = providers.environmentVariable("PLEZY_ANVIL_CONTEXT_ROOT").orNull
  ?.takeIf(String::isNotBlank)
  ?.let { File(it) }
val allowPartialAndroidAnvilContextSet =
  providers.environmentVariable("PLEZY_ANVIL_ALLOW_PARTIAL_CONTEXT_SET").orNull == "1"
// Preserve bundled offline inference by default. Set this to 0 only for
// intentionally smaller builds that rely on verified on-demand downloads.
val defaultAndroidLiteRtModelRoot = rootProject.file("../assets/motion_models/litert")
val androidLiteRtModelRoot = providers.environmentVariable("PLEZY_LITERT_MODEL_ROOT").orNull
  ?.takeIf(String::isNotBlank)
  ?.let { File(it) }
  ?: defaultAndroidLiteRtModelRoot
val bundleAndroidLiteRtModels = providers.environmentVariable("PLEZY_LITERT_BUNDLE_MODELS").orNull != "0"
val supportedAndroidLiteRtUnbundledModelGroups = setOf("google-tensor", "npu", "samsung")
val androidLiteRtUnbundledModelGroups =
  providers.environmentVariable("PLEZY_LITERT_UNBUNDLED_MODEL_GROUPS").orNull
    ?.split(',')
    ?.map(String::trim)
    ?.filter(String::isNotEmpty)
    ?.toSet()
    ?: when {
      // These audio-only profiles do not ship video motion processing.
      automotiveMediaBuild -> supportedAndroidLiteRtUnbundledModelGroups
      // Play delivers compatible accelerator packs from this same signed AAB.
      playAiPacksBuild -> supportedAndroidLiteRtUnbundledModelGroups
      // Fire Tablet does not use Google Tensor AOT models. Keep its generic
      // NPU models in the APK while leaving only SoC-incompatible packs remote.
      amazonTabletBuild -> setOf("google-tensor", "samsung")
      // Normal video packages include every compatible model by default.
      else -> emptySet()
    }
if (!supportedAndroidLiteRtUnbundledModelGroups.containsAll(androidLiteRtUnbundledModelGroups)) {
  throw GradleException(
    "PLEZY_LITERT_UNBUNDLED_MODEL_GROUPS accepts only: " +
      supportedAndroidLiteRtUnbundledModelGroups.sorted().joinToString()
  )
}
val androidLiteRtSamsungRuntimeOverride = providers.environmentVariable("PLEZY_LITERT_SAMSUNG_RUNTIME_ROOT").orNull
  ?.takeIf(String::isNotBlank)
// JVM tests and lint do not package the app, so they do not need device runtimes.
val skipAndroidLiteRtProductionAssetsForValidation =
  providers.gradleProperty("plezy.skipAndroidLiteRtProductionAssetsForValidation").orNull == "true"
if (skipAndroidLiteRtProductionAssetsForValidation) {
  val requestedTasks = gradle.startParameter.taskNames
  val validationOnlyRequest = requestedTasks.isNotEmpty() &&
    requestedTasks.all {
      val task = it.substringAfterLast(':')
      task.startsWith("test", ignoreCase = true) || task == "lintDebug"
    }
  if (!validationOnlyRequest) {
    throw GradleException(
      "plezy.skipAndroidLiteRtProductionAssetsForValidation is only valid for JVM test and lintDebug tasks"
    )
  }
}
val androidLiteRtSamsungRuntimeRoot = androidLiteRtSamsungRuntimeOverride?.let { File(it) }
  ?: layout.buildDirectory.dir("plezy-litert-samsung-runtime").get().asFile
val androidHtpVersions = listOf("V68", "V69", "V73", "V75", "V79", "V81")
data class AndroidAnvilContextTargetSpec(val resolution: String, val socId: Int, val dspArch: String)
val androidAnvilContextTargets = linkedMapOf(
  "sm7325" to AndroidAnvilContextTargetSpec("720p", 35, "v68"),
  "sm8350" to AndroidAnvilContextTargetSpec("720p", 30, "v68"),
  "sm8350p" to AndroidAnvilContextTargetSpec("720p", 30, "v68"),
  "sm7450" to AndroidAnvilContextTargetSpec("720p", 41, "v69"),
  "sm7475" to AndroidAnvilContextTargetSpec("720p", 41, "v69"),
  "sm8450" to AndroidAnvilContextTargetSpec("720p", 36, "v69"),
  "sm8475" to AndroidAnvilContextTargetSpec("720p", 42, "v69"),
  "sm8550" to AndroidAnvilContextTargetSpec("1080p", 43, "v73"),
  "sm8650" to AndroidAnvilContextTargetSpec("1080p", 57, "v75"),
  "sm8750" to AndroidAnvilContextTargetSpec("1080p", 69, "v79"),
  "sm8850" to AndroidAnvilContextTargetSpec("1080p", 87, "v81")
)
val androidAnvilContextModels = listOf("anvil-s", "anvil-m")

fun validateAndroidAnvilContextPack(root: File, qairtSdkRoot: File) {
  val canonicalRoot = root.canonicalFile
  val manifestFile = canonicalRoot.resolve("manifest.json")
  if (!manifestFile.isFile) {
    throw GradleException("PLEZY_ANVIL_CONTEXT_ROOT is missing manifest.json")
  }
  @Suppress("UNCHECKED_CAST")
  val manifest = groovy.json.JsonSlurper().parse(manifestFile) as? Map<*, *>
    ?: throw GradleException("Android ANVIL context manifest is not a JSON object")
  // Keep the artifact gate aligned with the model and source pins in the context generator.
  if (
    (manifest["schema_version"] as? Number)?.toInt() != 2 ||
    manifest["runtime"] != "Qualcomm QNN HTP" ||
    manifest["quantization"] != "W8A8" ||
    manifest["anvil_source_revision"] != "f701fd9b01b9fbb20822637b5d82cac626079e5f" ||
    manifest["anvil_model_revision"] != "fa97e30f6aabe897bd4f6f82d971ad607f5d61fa"
  ) {
    throw GradleException(
      "Android ANVIL context manifest has unsupported schema, runtime, quantization, or model provenance"
    )
  }
  @Suppress("UNCHECKED_CAST")
  val selection = manifest["selection"] as? Map<*, *>
    ?: throw GradleException("Android ANVIL context manifest has no selection")
  fun stringList(value: Any?, label: String): List<String> {
    val values = value as? List<*> ?: throw GradleException("Android ANVIL manifest has no $label list")
    val strings = values.map { it as? String ?: throw GradleException("Android ANVIL manifest has an invalid $label entry") }
    if (strings.isEmpty() || strings.distinct().size != strings.size) {
      throw GradleException("Android ANVIL manifest has an empty or duplicate $label list")
    }
    return strings
  }

  val selectedTargets = stringList(selection["targets"], "target")
  val selectedModels = stringList(selection["models"], "model")
  if (selectedTargets.any { it !in androidAnvilContextTargets }) {
    throw GradleException("Android ANVIL manifest selects an unsupported SoC target")
  }
  if (selectedModels.any { it !in androidAnvilContextModels }) {
    throw GradleException("Android ANVIL manifest selects an unsupported model")
  }

  val qairtMetadata = manifest["qairt_sdk"] as? Map<*, *>
    ?: throw GradleException("Android ANVIL context manifest has no QAIRT SDK provenance")
  val sdkYamlSha256 = qairtMetadata["sdk_yaml_sha256"] as? String
    ?: throw GradleException("Android ANVIL context manifest has no QAIRT sdk.yaml checksum")
  val sdkYaml = qairtSdkRoot.resolve("sdk.yaml")
  if (!sdkYaml.isFile) throw GradleException("QAIRT_SDK_ROOT is missing sdk.yaml")
  verifySha256(sdkYaml, sdkYamlSha256, "QAIRT sdk.yaml used to compile ANVIL contexts")

  val expectedPaths = selectedTargets.flatMap { target ->
    val resolution = androidAnvilContextTargets.getValue(target).resolution
    selectedModels.map { model -> "$target/$model-$resolution/context.serialized.bin" }
  }.toSet()
  val entries = manifest["contexts"] as? List<*>
    ?: throw GradleException("Android ANVIL context manifest has no contexts list")
  val manifestPaths = mutableSetOf<String>()
  for (rawEntry in entries) {
    val entry = rawEntry as? Map<*, *>
      ?: throw GradleException("Android ANVIL context manifest contains an invalid context entry")
    val target = entry["target"] as? String
      ?: throw GradleException("Android ANVIL context entry has no target")
    val model = entry["model"] as? String
      ?: throw GradleException("Android ANVIL context entry has no model")
    val resolution = entry["resolution"] as? String
      ?: throw GradleException("Android ANVIL context entry has no resolution")
    val contextPath = entry["context_path"] as? String
      ?: throw GradleException("Android ANVIL context entry has no path")
    val targetSpec = androidAnvilContextTargets[target]
      ?: throw GradleException("Android ANVIL context entry selects an unsupported SoC target: $target")
    val expectedPath = "$target/$model-${targetSpec.resolution}/context.serialized.bin"
    val socId = (entry["soc_id"] as? Number)?.toInt()
    if (
      model !in androidAnvilContextModels ||
      resolution != targetSpec.resolution ||
      contextPath != expectedPath ||
      entry["soc_model"] != target.uppercase() ||
      socId != targetSpec.socId ||
      entry["dsp_arch"] != targetSpec.dspArch
    ) {
      throw GradleException("Android ANVIL context entry does not match a supported target/model path: $contextPath")
    }
    val inputShape = (entry["input_shape"] as? List<*>)?.map { (it as? Number)?.toInt() }
      ?: throw GradleException("Android ANVIL context entry has no input shape: $contextPath")
    val onnxSha256 = entry["onnx_sha256"] as? String
      ?: throw GradleException("Android ANVIL context entry has no ONNX SHA-256: $contextPath")
    if (!Regex("^[0-9a-f]{64}$").matches(onnxSha256)) {
      throw GradleException("Android ANVIL context entry has an invalid ONNX SHA-256: $contextPath")
    }
    val expectedShape = if (targetSpec.resolution == "720p") listOf(1, 6, 720, 1280) else listOf(1, 6, 1080, 1920)
    if (inputShape != expectedShape) {
      throw GradleException("Android ANVIL context entry has the wrong input shape: $contextPath")
    }
    if (contextPath !in expectedPaths || !manifestPaths.add(contextPath)) {
      throw GradleException("Android ANVIL context manifest contains an unselected or duplicate path: $contextPath")
    }

    val contextFile = canonicalRoot.resolve(contextPath).canonicalFile
    if (!contextFile.path.startsWith(canonicalRoot.path + File.separator) || !contextFile.isFile) {
      throw GradleException("Android ANVIL context is missing or escapes its context root: $contextPath")
    }
    val expectedBytes = (entry["context_bytes"] as? Number)?.toLong()
      ?: throw GradleException("Android ANVIL context entry has no byte count: $contextPath")
    if (expectedBytes <= 0L || contextFile.length() != expectedBytes) {
      throw GradleException("Android ANVIL context has the wrong size: $contextPath")
    }
    val expectedSha256 = entry["context_sha256"] as? String
      ?: throw GradleException("Android ANVIL context entry has no SHA-256: $contextPath")
    if (!Regex("^[0-9a-f]{64}$").matches(expectedSha256)) {
      throw GradleException("Android ANVIL context entry has an invalid SHA-256: $contextPath")
    }
    verifySha256(contextFile, expectedSha256, "Android ANVIL context $contextPath")
  }
  if (manifestPaths != expectedPaths) {
    throw GradleException("Android ANVIL context manifest does not cover its selected target/model set")
  }
  val diskPaths = canonicalRoot.walkTopDown()
    .filter { it.isFile && it.name == "context.serialized.bin" }
    .map { it.relativeTo(canonicalRoot).path.replace(File.separatorChar, '/') }
    .toSet()
  if (diskPaths != manifestPaths) {
    throw GradleException("Android ANVIL context directory contains files not described by manifest.json")
  }
}

val androidAnvilRuntimeDir = layout.buildDirectory.dir("plezy-anvil-runtime").get().asFile
val stageAndroidAnvilRuntime = tasks.register<Sync>("stageAndroidAnvilRuntime") {
  qairtSdkRoot?.let { sdk ->
    from(sdk.resolve("lib/aarch64-android")) {
      include("libQnnHtp.so", "libQnnSystem.so", "libQnnHtpPrepare.so")
      into("jniLibs/arm64-v8a")
    }
    androidHtpVersions.forEach { version ->
      from(sdk.resolve("lib/aarch64-android/libQnnHtp${version}Stub.so")) {
        into("jniLibs/arm64-v8a")
      }
      from(sdk.resolve("lib/hexagon-${version.lowercase()}/unsigned/libQnnHtp${version}Skel.so")) {
        into("assets/anvil/htp")
      }
    }
  }
  androidAnvilContextsRoot?.let { contextRoot ->
    from(contextRoot) {
      include("**/context.serialized.bin", "manifest.json")
      into("assets/anvil/contexts")
    }
  }
  into(androidAnvilRuntimeDir)
  onlyIf { qairtSdkRoot != null || androidAnvilContextsRoot != null }
  doFirst {
    val sdk = qairtSdkRoot ?: run {
      if (androidAnvilContextsRoot != null) {
        throw GradleException("PLEZY_ANVIL_CONTEXT_ROOT requires QAIRT_SDK_ROOT for the HTP runtime libraries")
      }
      return@doFirst
    }
    val required = listOf(
      sdk.resolve("include/QNN/QnnInterface.h"),
      sdk.resolve("lib/aarch64-android/libQnnHtp.so"),
      sdk.resolve("lib/aarch64-android/libQnnSystem.so"),
      sdk.resolve("lib/aarch64-android/libQnnHtpPrepare.so")
    ) + androidHtpVersions.flatMap { version ->
      listOf(
        sdk.resolve("lib/aarch64-android/libQnnHtp${version}Stub.so"),
        sdk.resolve("lib/hexagon-${version.lowercase()}/unsigned/libQnnHtp${version}Skel.so")
      )
    }
    val missing = required.filterNot(File::isFile)
    if (missing.isNotEmpty()) {
      throw GradleException("QAIRT SDK is incomplete for the Android ANVIL V68/V69/V73/V75/V79/V81 runtimes: ${missing.joinToString()}")
    }
    androidAnvilContextsRoot?.let { root ->
      validateAndroidAnvilContextPack(root, sdk)
      val requiredContexts = androidAnvilContextTargets.flatMap { (soc, target) ->
        listOf("anvil-s-${target.resolution}", "anvil-m-${target.resolution}").map { model ->
          root.resolve("$soc/$model/context.serialized.bin")
        }
      }
      val missingContexts = requiredContexts.filterNot(File::isFile)
      val presentContexts = requiredContexts.size - missingContexts.size
      if (presentContexts == 0) {
        throw GradleException("Android ANVIL context set contains none of the supported target/model files")
      }
      if (missingContexts.isNotEmpty() && !allowPartialAndroidAnvilContextSet) {
        throw GradleException("Android ANVIL context set is incomplete: ${missingContexts.joinToString()}")
      }
      if (missingContexts.isNotEmpty()) {
        logger.lifecycle(
          "Packaging $presentContexts of ${requiredContexts.size} ANVIL contexts; " +
            "devices without a matching context will fall back from QNN HTP"
        )
      }
    }
  }
}

// LiteRT CompiledModel C API and the vendor plugins are pinned to one Maven
// release and checksum-verified before extraction. NPU runtimes remain
// optional at execution time; the APK carries the available provider plugins
// and LiteRT reports which accelerator actually compiled the graph.
val liteRtVersion = "2.3.0"
// Keep this Android runtime on the OpenVINO release pinned by LiteRT 2.3.0's
// third_party/intel_openvino/openvino_version.bzl. The LiteRT provider AAR
// contains the adapter but intentionally omits these OpenVINO runtime .so files.
val openVinoAndroidVersion = "2026.3.1"
val openVinoAndroidBuild = "22476.56d9685302d"
val openVinoAndroidArchive = "openvino-android-$openVinoAndroidVersion.tgz"
val openVinoAndroidRoot = "openvino_toolkit_android_$openVinoAndroidVersion.${openVinoAndroidBuild}_x86_64"
val androidLiteRtArtifactDir = layout.buildDirectory.dir("plezy-litert-downloads").get().asFile
val androidLiteRtRuntimeDir = layout.buildDirectory.dir("plezy-litert-runtime").get().asFile
val androidLiteRtModelAssetsDir = layout.buildDirectory.dir("plezy-litert-model-assets").get().asFile
val androidLiteRtAiPackAssetsDir = layout.buildDirectory.dir("plezy-litert-ai-packs").get().asFile
val androidLiteRtAbis = setOf("arm64-v8a", "armeabi-v7a", "x86_64")
val androidLiteRtArtifacts = linkedMapOf(
  "litert_cc_sdk.zip" to Pair(
    "https://github.com/google-ai-edge/LiteRT/releases/download/v$liteRtVersion/litert_cc_sdk.zip",
    "44ebb188ae1a510f233639fa499928fdaaba46436a153a2dbfbb9d87d59728d2"
  ),
  "litert-$liteRtVersion.aar" to Pair(
    "https://dl.google.com/dl/android/maven2/com/google/ai/edge/litert/litert/$liteRtVersion/litert-$liteRtVersion.aar",
    "9508c6e9142646f0f2bc1fe68b3925fb470ee7ddd29114540339a04a8ab189dc"
  ),
  "litert-gpu-$liteRtVersion.aar" to Pair(
    "https://dl.google.com/dl/android/maven2/com/google/ai/edge/litert/litert-gpu/$liteRtVersion/litert-gpu-$liteRtVersion.aar",
    "173a4c3813601f7e9542f4e6a49e237775e2f9ce1e0948f35407098bffb1824f"
  ),
  "litert-npu-runtime-qualcomm-$liteRtVersion.aar" to Pair(
    "https://dl.google.com/dl/android/maven2/com/google/ai/edge/litert/litert-npu-runtime-qualcomm/$liteRtVersion/litert-npu-runtime-qualcomm-$liteRtVersion.aar",
    "55aa22e89b7decb9e2f56548188b9e8c42cc8f7a828e2ec4a17715079b313679"
  ),
  "litert-npu-runtime-mediatek-$liteRtVersion.aar" to Pair(
    "https://dl.google.com/dl/android/maven2/com/google/ai/edge/litert/litert-npu-runtime-mediatek/$liteRtVersion/litert-npu-runtime-mediatek-$liteRtVersion.aar",
    "949fcd3a40d597f07473eb8d6b4d89ab6343b5a8fd2d21c118e2855e613c4587"
  ),
  "litert-npu-runtime-google-tensor-$liteRtVersion.aar" to Pair(
    "https://dl.google.com/dl/android/maven2/com/google/ai/edge/litert/litert-npu-runtime-google-tensor/$liteRtVersion/litert-npu-runtime-google-tensor-$liteRtVersion.aar",
    "5f38ab3de4b99ef75edf13c595cf0c090b10a82d9697f5b55703409757e786f7"
  ),
  "litert-npu-runtime-intel-openvino-$liteRtVersion.aar" to Pair(
    "https://dl.google.com/dl/android/maven2/com/google/ai/edge/litert/litert-npu-runtime-intel-openvino/$liteRtVersion/litert-npu-runtime-intel-openvino-$liteRtVersion.aar",
    "ea5eb69272b3579e6480b527cf1f8d1f1703f789df130fff34ea93997f674f93"
  ),
  openVinoAndroidArchive to Pair(
    "https://storage.openvinotoolkit.org/repositories/openvino/packages/$openVinoAndroidVersion/linux/openvino_toolkit_android_$openVinoAndroidVersion.${openVinoAndroidBuild}_x86_64.tgz",
    "757eb8140039c9060a9e2668dc3885ab0daf24fabe7adf71a8e9e81da148049c"
  )
)
val downloadAndroidLiteRtArtifacts = tasks.register("downloadAndroidLiteRtArtifacts") {
  outputs.files(androidLiteRtArtifacts.keys.map { File(androidLiteRtArtifactDir, it) })
  doLast {
    androidLiteRtArtifactDir.mkdirs()
    androidLiteRtArtifacts.forEach { (name, artifact) ->
      val (sourceUrl, expectedSha256) = artifact
      val destination = File(androidLiteRtArtifactDir, name)
      if (destination.isFile) {
        try {
          verifySha256(destination, expectedSha256, "LiteRT $name")
          return@forEach
        } catch (_: GradleException) {
          destination.delete()
        }
      }
      val partial = File(destination.parentFile, "${destination.name}.partial")
      try {
        URL(sourceUrl).openStream().use { input ->
          partial.outputStream().use { output -> input.copyTo(output) }
        }
        verifySha256(partial, expectedSha256, "LiteRT $name")
        if (!partial.renameTo(destination)) {
          throw GradleException("Could not promote downloaded LiteRT artifact $name")
        }
      } catch (error: Exception) {
        partial.delete()
        throw GradleException(
          "Could not stage pinned LiteRT artifact $name (${error.javaClass.simpleName}: ${error.message})",
          error
        )
      }
    }
  }
}
val buildAndroidSamsungLiteRtRuntime = tasks.register<Exec>("buildAndroidSamsungLiteRtRuntime") {
  val bootstrap = rootProject.file("../scripts/motion/prepare_android_samsung_litert_runtime.py")
  inputs.files(
    bootstrap,
    rootProject.file("../scripts/motion/build_android_samsung_litert_runtime.sh"),
    rootProject.file("../scripts/motion/android_litert_samsung_flatbuffers.patch")
  )
  outputs.dir(androidLiteRtSamsungRuntimeRoot)
  onlyIf { !automotiveMediaBuild && androidLiteRtSamsungRuntimeOverride == null && "arm64-v8a" in androidPackageAbis }
  doFirst { environment("ANDROID_HOME", android.sdkDirectory.absolutePath) }
  val python = if (System.getProperty("os.name").lowercase().contains("windows")) "python" else "python3"
  commandLine(python, bootstrap.absolutePath, "--output", androidLiteRtSamsungRuntimeRoot.absolutePath)
}
val stageAndroidLiteRtArtifacts = tasks.register<Sync>("stageAndroidLiteRtArtifacts") {
  inputs.property("abis", androidPackageAbis.sorted())
  dependsOn(downloadAndroidLiteRtArtifacts)
  dependsOn(buildAndroidSamsungLiteRtRuntime)
  from(provider { zipTree(File(androidLiteRtArtifactDir, "litert_cc_sdk.zip")) }) {
    include("litert_cc_sdk/litert/**")
    eachFile {
      val segments = relativePath.segments
      val headerRootIndex = segments.indices.firstOrNull { index ->
        segments[index] == "litert" && index > 0 && segments[index - 1] == "litert_cc_sdk"
      } ?: throw GradleException("LiteRT C++ SDK archive entry is outside its public headers: $relativePath")
      relativePath = RelativePath(
        true,
        "sdk",
        "litert_cc_sdk",
        *segments.drop(headerRootIndex).toTypedArray()
      )
    }
  }
  androidLiteRtArtifacts.keys.filter { it.endsWith(".aar") }.forEach { aarName ->
    from(provider { zipTree(File(androidLiteRtArtifactDir, aarName)) }) {
      include("jni/**/*.so")
      exclude("jni/**/libc++_shared.so")
      eachFile {
        val abiIndex = relativePath.segments.indexOfFirst { it in androidLiteRtAbis }
        if (abiIndex < 0) {
          throw GradleException("LiteRT AAR contains a native library outside the supported ABIs: $relativePath")
        }
        if (relativePath.segments[abiIndex] !in androidPackageAbis) exclude()
        relativePath = RelativePath(
          true,
          "jniLibs",
          *relativePath.segments.drop(abiIndex).toTypedArray()
        )
      }
    }
  }
  from(
    provider {
      tarTree(resources.gzip(File(androidLiteRtArtifactDir, openVinoAndroidArchive)))
    }
  ) {
    include(
      "$openVinoAndroidRoot/runtime/lib/intel64/libopenvino.so",
      "$openVinoAndroidRoot/runtime/lib/intel64/libopenvino_intel_npu_plugin.so",
      "$openVinoAndroidRoot/runtime/lib/intel64/libopenvino_ir_frontend.so",
      "$openVinoAndroidRoot/runtime/lib/intel64/libopenvino_tensorflow_lite_frontend.so",
      "$openVinoAndroidRoot/runtime/3rdparty/tbb/lib/libtbb.so"
    )
    eachFile {
      if ("x86_64" !in androidPackageAbis) exclude()
      relativePath = RelativePath(true, "jniLibs", "x86_64", name)
    }
  }
  if ("arm64-v8a" in androidPackageAbis) {
    androidLiteRtSamsungRuntimeRoot.let { runtimeRoot ->
      inputs.file(runtimeRoot.resolve("BUILD_INFO.txt"))
      inputs.file(runtimeRoot.resolve("SHA256SUMS"))
      from(runtimeRoot) {
        include(
          "arm64-v8a/libLiteRtCompilerPlugin_Samsung.so",
          "arm64-v8a/libLiteRtDispatch_Samsung.so"
        )
        into("jniLibs")
      }
      from(runtimeRoot.resolve("litecore")) {
        include("lib/arm64-v8a/*.so")
        into("assets/litert/samsung/litecore")
      }
      from(runtimeRoot) {
        include("BUILD_INFO.txt", "SHA256SUMS", "source.json", "adapter-source.json", "Exynos_AI_LiteCore_License.pdf", "LiteRT-LICENSE.txt")
        into("assets/litert/samsung")
      }
    }
  }
  includeEmptyDirs = false
  into(androidLiteRtRuntimeDir)
  doFirst {
    if ("arm64-v8a" in androidPackageAbis) {
      androidLiteRtSamsungRuntimeRoot.let { runtimeRoot ->
        val required = listOf(
          runtimeRoot.resolve("arm64-v8a/libLiteRtCompilerPlugin_Samsung.so"),
          runtimeRoot.resolve("arm64-v8a/libLiteRtDispatch_Samsung.so"),
          runtimeRoot.resolve("litecore/lib/arm64-v8a/libgraph_wrapper.so"),
          runtimeRoot.resolve("litecore/lib/arm64-v8a/libgraphgen_api.so")
        )
        val missing = required.filterNot(File::isFile)
        val sdkLibraries = runtimeRoot.resolve("litecore/lib/arm64-v8a")
          .listFiles()
          ?.filter { it.isFile && it.name.endsWith(".so") }
          .orEmpty()
        if (missing.isNotEmpty() || sdkLibraries.size < 2) {
          throw GradleException(
            "Samsung runtime packaging requires both LiteRT plugins and the LiteCore " +
              "Android runtime under litecore/lib/arm64-v8a; missing: ${missing.joinToString()}"
          )
        }
        val buildInfo = runtimeRoot.resolve("BUILD_INFO.txt")
        if (!buildInfo.isFile || !buildInfo.readText().contains("LiteRT source tag: v2.3.0")) {
          throw GradleException("Samsung runtime output must be built from LiteRT v2.3.0")
        }
        val checksums = runtimeRoot.resolve("SHA256SUMS")
        if (!checksums.isFile) {
          throw GradleException("Samsung runtime output is missing its SHA256SUMS file")
        }
        val expectedHashes = checksums.readLines().associate { line ->
          val match = Regex("^([0-9a-fA-F]{64})\\s+\\*?(.+)$").matchEntire(line)
            ?: throw GradleException("Samsung runtime SHA256SUMS has an invalid line: $line")
          match.groupValues[2].removePrefix("./") to match.groupValues[1]
        }
        (required + sdkLibraries).forEach { library ->
          val relativePath = runtimeRoot.toPath().relativize(library.toPath()).toString().replace(File.separatorChar, '/')
          val expectedHash = expectedHashes[relativePath]
            ?: throw GradleException("Samsung runtime SHA256SUMS has no entry for $relativePath")
          verifySha256(library, expectedHash, "Samsung runtime $relativePath")
        }
      }
    }
  }
  doLast {
    val requiredRuntimeFiles = listOf(
      "arm64-v8a/libLiteRt.so",
      "arm64-v8a/libLiteRtClGlAccelerator.so",
      "arm64-v8a/libLiteRtCompilerPlugin_Qualcomm.so",
      "arm64-v8a/libLiteRtDispatch_Qualcomm.so",
      "arm64-v8a/libLiteRtCompilerPlugin_MediaTek.so",
      "arm64-v8a/libLiteRtDispatch_MediaTek.so",
      "arm64-v8a/libLiteRtCompilerPlugin_google_tensor.so",
      "arm64-v8a/libLiteRtDispatch_GoogleTensor.so",
      "armeabi-v7a/libLiteRt.so",
      "armeabi-v7a/libLiteRtClGlAccelerator.so",
      "x86_64/libLiteRt.so",
      "x86_64/libLiteRtClGlAccelerator.so",
      "x86_64/libLiteRtCompilerPlugin_IntelOpenvino.so",
      "x86_64/libLiteRtDispatch_IntelOpenvino.so",
      "x86_64/libopenvino.so",
      "x86_64/libopenvino_intel_npu_plugin.so",
      "x86_64/libopenvino_ir_frontend.so",
      "x86_64/libopenvino_tensorflow_lite_frontend.so",
      "x86_64/libtbb.so"
    )
    val missing = requiredRuntimeFiles
      .filter { it.substringBefore('/') in androidPackageAbis }
      .map { File(androidLiteRtRuntimeDir, "jniLibs/$it") }
      .filterNot(File::isFile)
    if (missing.isNotEmpty()) {
      throw GradleException(
        "LiteRT runtime staging is incomplete under jniLibs: ${missing.joinToString { it.relativeTo(androidLiteRtRuntimeDir).path }}"
      )
    }
    val requiredSdkHeaders = listOf(
      "litert/build_common/build_config.h.in",
      "litert/c/litert_compiled_model.h",
      "litert/c/litert_environment.h",
      "litert/c/litert_environment_options.h",
      "litert/c/litert_model.h",
      "litert/c/litert_model_types.h",
      "litert/c/litert_options.h",
      "litert/c/litert_tensor_buffer.h",
      "litert/c/litert_tensor_buffer_requirements.h"
    )
    val missingHeaders = requiredSdkHeaders
      .map { File(androidLiteRtRuntimeDir, "sdk/litert_cc_sdk/$it") }
      .filterNot(File::isFile)
    if (missingHeaders.isNotEmpty()) {
      throw GradleException(
        "LiteRT C++ SDK staging is incomplete: ${missingHeaders.joinToString { it.relativeTo(androidLiteRtRuntimeDir).path }}"
      )
    }
  }
}
val stageAndroidLiteRtModels = tasks.register<Exec>("stageAndroidLiteRtModels") {
  val packer = rootProject.file("../scripts/motion/pack_android_litert_models.py")
  inputs.file(packer)
  inputs.dir(androidLiteRtModelRoot)
  inputs.property("abis", androidPackageAbis.sorted())
  inputs.property("bundled", bundleAndroidLiteRtModels)
  inputs.property("unbundledGroups", androidLiteRtUnbundledModelGroups.sorted())
  inputs.property("playAiPacks", playAiPacksBuild)
  outputs.dir(androidLiteRtModelAssetsDir)
  if (playAiPacksBuild) outputs.dir(androidLiteRtAiPackAssetsDir)
  val python = if (System.getProperty("os.name").lowercase().contains("windows")) "python" else "python3"
  commandLine(
    buildList {
      addAll(
        listOf(
          python,
          packer.absolutePath,
          "--input",
          androidLiteRtModelRoot.absolutePath,
          "--output",
          File(androidLiteRtModelAssetsDir, "litert/models").absolutePath,
          "--abis",
          androidPackageAbis.sorted().joinToString(",")
        )
      )
      if (!bundleAndroidLiteRtModels) {
        add("--unbundled")
      } else {
        androidLiteRtUnbundledModelGroups.sorted().forEach { group ->
          addAll(listOf("--exclude-bundled-group", group))
        }
      }
      if (playAiPacksBuild) {
        if (!bundleAndroidLiteRtModels ||
          !androidLiteRtUnbundledModelGroups.containsAll(setOf("npu", "google-tensor"))
        ) {
          throw GradleException("Play AI packs require bundled base models with NPU and Tensor groups excluded")
        }
        addAll(listOf("--play-ai-pack-output", androidLiteRtAiPackAssetsDir.absolutePath))
      }
    }
  )
}
// AGP consumes AI pack directories directly, without a mergeAssets task in the pack modules.
if (playAiPacksBuild) {
  tasks.matching { it.name.startsWith("assetPack") && it.name.endsWith("PreBundleTask") }.configureEach {
    dependsOn(":ai_packs:motion_npu:stagePleazyngAiPackModels", ":ai_packs:motion_tensor:stagePleazyngAiPackModels")
  }
}
val mpvFfmpegJniDir = File(mpvNativeDir, "ffmpeg/jni")
val mpvLibcxxJniDir = File(mpvNativeDir, "libcxx/jni")
val extractMpvNatives = tasks.register<Sync>("extractMpvNatives") {
  from(provider { zipTree(mpvAarNatives.singleFile) }) {
    include("jni/*/libavcodec.so", "jni/*/libavutil.so", "jni/*/libswresample.so")
    into("ffmpeg")
  }
  from(provider { zipTree(mpvAarNatives.singleFile) }) {
    include("jni/*/libc++_shared.so")
    into("libcxx")
  }
  into(mpvNativeDir)
  includeEmptyDirs = false
  doLast {
    val missing = mpvAbis.map { abi -> File(mpvLibcxxJniDir, "$abi/libc++_shared.so") }.filterNot(File::isFile)
    if (missing.isNotEmpty()) {
      throw GradleException("$mpvAarDependency carries no libc++ runtime for: ${missing.joinToString { it.parentFile.name }}")
    }
  }
}

val media3Version = "1.11.2"
val mpvFfmpegVersion = "9.0.2"
val mpvFfmpegSourceSha256 = "8c3850283eb25fa026482078a04051e0be17347b09ef81a0849bec15a96e002e"
val mpvFfmpegSourceUrl = "https://ffmpeg.org/releases/ffmpeg-$mpvFfmpegVersion.tar.xz"
val preparedMpvFfmpegSourceArchive = System.getenv("PLEZYNG_FFMPEG_SOURCE_ARCHIVE")
  ?.takeIf { it.isNotBlank() }
  ?.let(::File)
val mpvFfmpegDevelopmentDir = layout.buildDirectory.dir("libmpv-ffmpeg-development").get().asFile

// Build the Media3 JNI adapter against the same shared FFmpeg libraries that
// libmpv packages. Headers are pinned to libmpv's FFmpeg version and remain
// build-only; the APK contains one FFmpeg implementation for both players.
// Normal bundled engine AARs carry their matching installed FFmpeg headers.
// Legacy development overrides can still use the pinned release-source fallback.
val prepareMpvFfmpegDevelopment = tasks.register("prepareMpvFfmpegDevelopment") {
  dependsOn(extractMpvNatives)
  val manifest = File(mpvFfmpegDevelopmentDir, ".manifest")
  val libraries = listOf("avcodec", "avutil", "swresample")
  inputs.dir(mpvFfmpegJniDir)
  inputs.files(mpvAarNatives)
  if (felAarFile == null) {
    inputs.property("ffmpegVersion", mpvFfmpegVersion)
    inputs.property("sourceUrl", mpvFfmpegSourceUrl)
    inputs.property("sourceSha256", mpvFfmpegSourceSha256)
  }
  outputs.files(
    mpvAbis.flatMap { abi ->
      libraries.map { library -> File(mpvFfmpegDevelopmentDir, "native/$abi/lib$library.so") }
    }
  )
  outputs.dir(mpvFfmpegDevelopmentDir)
  outputs.file(manifest)
  doLast {
    val staging = File(
      mpvFfmpegDevelopmentDir.parentFile,
      "${mpvFfmpegDevelopmentDir.name}.staging-${UUID.randomUUID()}"
    )
    try {
      val includeDir = File(staging, "include")
      val nativeDir = File(staging, "native")
      staging.mkdirs()
      val ffmpegIdentity: String
      val nativeAar = mpvAarNatives.singleFile
      val hasBundledHeaders = ZipFile(nativeAar).use { it.getEntry("META-INF/plezyng-dv-engine.json") != null }
      if (!hasBundledHeaders) {
        throw GradleException("Pinned Android AAR is missing required FEL engine metadata and matching FFmpeg headers")
      }
      if (hasBundledHeaders) {
        val headerPrefix = "META-INF/plezyng-dv/ffmpeg-headers/"
        var perAbiHeaders = false
        val sourceCommit = ZipFile(nativeAar).use { archive ->
          val metadata = archive.getInputStream(archive.getEntry("META-INF/plezyng-dv-engine.json")).bufferedReader().use {
            groovy.json.JsonSlurper().parseText(it.readText()) as Map<*, *>
          }
          val sourceCommit = metadata["ffmpeg_commit"] as? String
            ?: throw GradleException("Experimental FEL AAR metadata has no FFmpeg source commit")
          if ((metadata["schema_version"] != 1 && metadata["schema_version"] != 2) ||
            metadata["engine_id"] != "plezyng-dv-fel-v1" ||
            metadata["ffmpeg_headers"] != headerPrefix
          ) {
            throw GradleException("Bundled FFmpeg headers have incompatible engine metadata")
          }
          val declaredAbis = (metadata["abis"] as? List<*>)?.filterIsInstance<String>()?.toSet()
          if (declaredAbis != allMpvAbis.toSet()) {
            throw GradleException("Pinned Android AAR FEL metadata does not cover every packaged ABI")
          }
          perAbiHeaders = metadata["schema_version"] == 2
          val hashes = metadata["header_sha256"] as? Map<*, *>
            ?: throw GradleException("Bundled FFmpeg headers have no checksum manifest")
          archive.entries().asSequence()
            .filter { !it.isDirectory && it.name.startsWith(headerPrefix) }
            .forEach { entry ->
              val relative = entry.name.removePrefix(headerPrefix)
              if (relative.isBlank() || relative.split('/').any { it == ".." }) {
                throw GradleException("Experimental FEL AAR contains an unsafe FFmpeg header path")
              }
              val destination = File(includeDir, relative).canonicalFile
              if (!destination.toPath().startsWith(includeDir.canonicalFile.toPath())) {
                throw GradleException("Experimental FEL AAR FFmpeg header escapes its include directory")
              }
              destination.parentFile.mkdirs()
              archive.getInputStream(entry).use { input ->
                destination.outputStream().use { output -> input.copyTo(output) }
              }
              val checksum = if (perAbiHeaders) {
                (hashes[relative.substringBefore('/')] as? Map<*, *>)?.get(relative.substringAfter('/'))
              } else {
                hashes[relative]
              }
              if (checksum !is String) throw GradleException("Bundled FFmpeg header has no checksum: $relative")
              verifySha256(destination, checksum, "bundled FFmpeg header $relative")
            }
          sourceCommit
        }
        val requiredHeaders = listOf(
          "libavcodec/avcodec.h",
          "libavcodec/mediacodec.h",
          "libavcodec/jni.h",
          "libavutil/avconfig.h",
          "libavutil/channel_layout.h",
          "libswresample/swresample.h"
        )
        val roots = if (perAbiHeaders) mpvAbis.map { File(includeDir, it) } else listOf(includeDir)
        val missingHeaders = roots.flatMap { root -> requiredHeaders.map { File(root, it) } }.filterNot(File::isFile)
        if (missingHeaders.isNotEmpty()) {
          throw GradleException("Experimental FEL AAR is missing matching FFmpeg headers: ${missingHeaders.joinToString()}")
        }
        ffmpegIdentity = sourceCommit
      } else {
        val sourceArchive = File(staging, "ffmpeg-$mpvFfmpegVersion.tar.xz")
        try {
          if (preparedMpvFfmpegSourceArchive != null) {
            if (!preparedMpvFfmpegSourceArchive.isFile) {
              throw GradleException(
                "Configured FFmpeg source archive does not exist: $preparedMpvFfmpegSourceArchive"
              )
            }
            preparedMpvFfmpegSourceArchive.copyTo(sourceArchive, overwrite = true)
          } else {
            providers.exec {
              commandLine(
                "curl",
                "-fsSL",
                "--retry", "3",
                "--retry-connrefused",
                "--retry-delay", "2",
                "--connect-timeout", "30",
                "--max-time", "180",
                mpvFfmpegSourceUrl,
                "-o", sourceArchive.absolutePath
              )
            }.result.get().assertNormalExitValue()
          }
        } catch (error: Exception) {
          throw GradleException(
            "Failed to prepare FFmpeg $mpvFfmpegVersion headers: ${error.message}",
            error
          )
        }
        verifySha256(sourceArchive, mpvFfmpegSourceSha256, "FFmpeg $mpvFfmpegVersion source")

        val extractedSource = File(staging, "source").apply { mkdirs() }
        try {
          providers.exec {
            commandLine(
              "tar",
              "-xJf",
              sourceArchive.absolutePath,
              "--no-same-owner",
              "--strip-components=1",
              "-C",
              extractedSource.absolutePath
            )
          }.result.get().assertNormalExitValue()
        } catch (error: Exception) {
          throw GradleException("Failed to extract FFmpeg $mpvFfmpegVersion headers", error)
        }
        listOf("libavcodec", "libavutil", "libswresample").forEach { library ->
          project.copy {
            from(File(extractedSource, library)) {
              include("*.h")
            }
            into(File(includeDir, library))
          }
        }
        File(includeDir, "libavutil/avconfig.h").writeText(
          """
          |/* Generated for Plezy's little-endian Android ABIs. */
          |#ifndef AVUTIL_AVCONFIG_H
          |#define AVUTIL_AVCONFIG_H
          |#define AV_HAVE_BIGENDIAN 0
          |#define AV_HAVE_FAST_UNALIGNED 0
          |#endif /* AVUTIL_AVCONFIG_H */
          |
          """.trimMargin()
        )
        sourceArchive.delete()
        extractedSource.deleteRecursively()
        ffmpegIdentity = "$mpvFfmpegVersion:$mpvFfmpegSourceSha256"
      }

      project.copy {
        from(mpvFfmpegJniDir) {
          include(libraries.map { library -> "*/lib$library.so" })
        }
        includeEmptyDirs = false
        into(nativeDir)
      }

      val missing = mpvAbis.flatMap { abi ->
        libraries.map { library -> File(nativeDir, "$abi/lib$library.so") }
      }.filterNot(File::isFile)
      if (missing.isNotEmpty()) {
        throw GradleException(
          "$mpvAarDependency is missing FFmpeg libraries: ${missing.joinToString { it.relativeTo(staging).path }}"
        )
      }
      File(staging, ".manifest").writeText(
        "ffmpeg=$ffmpegIdentity\n"
      )
      promoteDirectory(staging, mpvFfmpegDevelopmentDir)
    } finally {
      staging.deleteRecursively()
    }
  }
}

val doviVersion = "2.3.1"
val doviDir = layout.buildDirectory.dir("libdovi").get().asFile
val doviArtifacts = mapOf(
  "arm64-v8a" to Pair(
    "aarch64-linux-android",
    "9d2983fc86f2f9e6da54c3c84ba8ea3a528690619f312ff4620198071b84e9ae"
  ),
  "armeabi-v7a" to Pair(
    "armv7-linux-androideabi",
    "ed6fec8bf744e41c661b97f5fc4bf1197ebe9b09a140cbde369728e790ee3a68"
  ),
  "x86" to Pair(
    "i686-linux-android",
    "50f0a5606e617dff8976b9e7930a23272f4804882a35a6f0f2b2f2d3f8ed7135"
  ),
  "x86_64" to Pair(
    "x86_64-linux-android",
    "eba59678f89b792f5c6f802962e237542fe8328f6aa03a0a90ee77353dac3194"
  )
)
// A local engine AAR may intentionally contain only the ABI being qualified.
// Download and validate just the matching libdovi archive for that build.
val requiredDoviArtifacts = if (felAarFile != null) {
  doviArtifacts.filterKeys { it in mpvAbis }
} else {
  doviArtifacts
}
val doviBaseUrl = "https://github.com/edde746/libdovi-builds/releases/download/v$doviVersion"

val downloadLibdovi = tasks.register("downloadLibdovi") {
  val manifest = File(doviDir, ".manifest")
  inputs.property("version", doviVersion)
  inputs.property("baseUrl", doviBaseUrl)
  requiredDoviArtifacts.forEach { (abi, artifact) ->
    inputs.property("$abi.triple", artifact.first)
    inputs.property("$abi.sha256", artifact.second)
    inputs.property("$abi.sourceUrl", "$doviBaseUrl/libdovi-${artifact.first}.tar.gz")
  }
  outputs.files(requiredDoviArtifacts.keys.map { abi -> File(doviDir, "$abi/lib/libdovi.a") } + manifest)
  doLast {
    doviDir.parentFile.mkdirs()
    val staging = File(doviDir.parentFile, "${doviDir.name}.staging-${UUID.randomUUID()}")
    try {
      staging.mkdirs()
      val downloads = File(staging, ".downloads").apply { mkdirs() }
      requiredDoviArtifacts.forEach { (abi, artifact) ->
        val (triple, expectedSha256) = artifact
        val archiveName = "libdovi-$triple.tar.gz"
        val archive = File(downloads, archiveName)
        val sourceUrl = "$doviBaseUrl/$archiveName"
        try {
          providers.exec {
            commandLine("curl", "-sfL", sourceUrl, "-o", archive.absolutePath)
          }.result.get().assertNormalExitValue()
        } catch (error: Exception) {
          throw GradleException("Failed to download $archiveName v$doviVersion", error)
        }
        verifySha256(archive, expectedSha256, "$archiveName v$doviVersion")

        val outDir = File(staging, "$abi/lib").apply { mkdirs() }
        try {
          providers.exec {
            // Release archives preserve the packager's uid/gid. This build
            // runs unprivileged on CI and in development containers, where
            // restoring those owners makes GNU tar exit nonzero.
            commandLine("tar", "-xzf", archive.absolutePath, "--no-same-owner", "-C", outDir.absolutePath)
          }.result.get().assertNormalExitValue()
        } catch (error: Exception) {
          throw GradleException("Failed to extract $archiveName", error)
        }
        if (!File(outDir, "libdovi.a").isFile) {
          throw GradleException("$archiveName did not contain the expected libdovi.a")
        }
      }
      if (!downloads.deleteRecursively()) {
        throw GradleException("Failed to clean staged libdovi archives")
      }
      val manifestText = buildString {
        append("version=$doviVersion\n")
        requiredDoviArtifacts.forEach { (abi, artifact) ->
          append("$abi=${artifact.first},${artifact.second}\n")
        }
      }
      File(staging, ".manifest").writeText(manifestText)
      promoteDirectory(staging, doviDir)
    } finally {
      staging.deleteRecursively()
    }
  }
}

// Separate AAOS media distribution: the host renders browse/playback. Normal
// phone/TV/video manifests and parked-only behavior remain the default.
android {
  if (automotiveMediaBuild) sourceSets.getByName("main").manifest.srcFile("src/automotiveMedia/AndroidManifest.xml")
  if (playAiPacksBuild) {
    assetPacks += listOf(":ai_packs:motion_npu", ":ai_packs:motion_tensor")
    bundle {
      deviceTargetingConfig = file("device_targeting_config.xml")
      deviceGroup {
        enableSplit = true
        defaultGroup = "other"
      }
    }
  }
  namespace = "com.edde746.plezy"
  // permission_handler_android uses Android 17 API constants.
  compileSdk = 37
  buildToolsVersion = "36.1.0"
  ndkVersion = "29.0.14206865"

  // Android Automotive OS driver-distraction state (CarUxRestrictionsManager). This is a platform
  // stub, not a shipped dependency: the classes exist only on AAOS images, so every use is guarded
  // by FEATURE_AUTOMOTIVE and the manifest declares `uses-library android.car required=false`.
  useLibrary("android.car")

  buildFeatures {
    buildConfig = true
  }

  compileOptions {
    isCoreLibraryDesugaringEnabled = true
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
  }

  defaultConfig {
    applicationId = "org.snapetech.pleazyng"
    buildConfigField("boolean", "AUTOMOTIVE_MEDIA", automotiveMediaBuild.toString())
    buildConfigField("boolean", "PLAY_AI_MODEL_PACKS", playAiPacksBuild.toString())
    if (felAarFile != null) {
      // Keep experimental native builds installable beside the signed app.
      // This avoids asking testers to uninstall their normal client and lose
      // its local state just to try a locally built FEL engine.
      applicationIdSuffix = ".dvfel"
      versionNameSuffix = "-dvfel"
    }
    minSdk = if (automotiveMediaBuild) 28 else 25 // Fire OS 6.x (API 25); the mpv-android AAR shares the same floor
    targetSdk = flutter.targetSdkVersion
    // Amazon distributes one APK per device. Keep version codes unique and
    // increasing with minSdk: Fire TV (25), tablets (25), Automotive (28).
    versionCode = flutter.versionCode
    manifestPlaceholders["touchscreenRequired"] = amazonTabletBuild.toString()
    versionName = flutter.versionName
    testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"

    if (automotiveMediaBuild) {
      ndk {
        abiFilters.clear()
        abiFilters += androidPackageAbis
      }
    }

    if (felAarFile != null) {
      ndk {
        abiFilters.clear()
        abiFilters += mpvAbis
      }
    }

    externalNativeBuild {
      cmake {
        arguments += listOf(
          "-DPLEAZYNG_AUTOMOTIVE_MEDIA=${if (automotiveMediaBuild) "ON" else "OFF"}",
          "-DDOVI_ENABLE_LIBDOVI=ON",
          "-DDOVI_LIBDOVI_PREBUILT_ROOT=${doviDir.absolutePath}",
          "-DMPV_FFMPEG_ROOT=${mpvFfmpegDevelopmentDir.absolutePath}",
          "-DLITERT_CC_SDK_ROOT=${File(androidLiteRtRuntimeDir, "sdk/litert_cc_sdk").absolutePath}",
          "-DLITERT_ANDROID_RUNTIME_ROOT=${File(androidLiteRtRuntimeDir, "jniLibs").absolutePath}"
        )
      }
    }

    if (System.getenv("AMAZON") != null && felAarFile == null) {
      versionCode = when {
        automotiveMediaBuild -> 1_000_000_000 + (flutter.versionCode ?: 0)
        amazonTabletBuild -> 500_000_000 + (flutter.versionCode ?: 0)
        else -> (flutter.versionCode ?: 0) + 3000
      }
      ndk {
        abiFilters.clear()
        // Play ships a separate x86_64 APK. Amazon device packages use their
        // requested Fire OS ABIs, so this dynamic filter is not ChromeOS coverage.
        //noinspection ChromeOsAbiSupport
        abiFilters += androidPackageAbis
      }
    }
  }

  externalNativeBuild {
    cmake {
      path = file("src/main/cpp/CMakeLists.txt")
      version = "4.1.2"
    }
  }

  signingConfigs {
    create("release") {
      val keystorePropertiesFile = rootProject.file("key.properties")
      if (keystorePropertiesFile.exists()) {
        val keystoreProperties = Properties()
        keystoreProperties.load(FileInputStream(keystorePropertiesFile))

        keyAlias = keystoreProperties["keyAlias"] as String
        keyPassword = keystoreProperties["keyPassword"] as String
        storeFile = file(keystoreProperties["storeFile"] as String)
        storePassword = keystoreProperties["storePassword"] as String
      }
    }
  }

  buildTypes {
    release {
      // Only use release signing if key.properties exists (not in CI/CD)
      val keystorePropertiesFile = rootProject.file("key.properties")
      if (keystorePropertiesFile.exists()) {
        signingConfig = signingConfigs.getByName("release")
      }
      // If key.properties doesn't exist, it will use debug signing for CI builds
      ndk {
        debugSymbolLevel = "FULL"
      }
    }

    // Instrumentation target that runs R8 (see testBuildType below).
    //
    // R8 only ever ran on `release`, so every gate in this repository exercised code
    // the shipped APK does not contain: reflective lookups, JNI callbacks and native
    // library loading can all break under shrinking while every debug check passes.
    // #1703 shipped that way — DefaultRenderersFactory's Class.forName for the bundled
    // FFmpeg audio renderer failed in release builds only.
    //
    // Use release Dart artifacts and engine together, with debug signing for tests.
    // Flutter registers engine dependencies as soon as the build type is created,
    // before this block runs. Changing debuggability here selects debug Dart snapshots
    // later while leaving the release engine dependency installed, which aborts the VM.
    create("minified") {
      initWith(getByName("release"))
      isDebuggable = false
      // Resource shrinking is orthogonal to the reachability this variant guards and
      // would only slow the instrumentation build down.
      isShrinkResources = false
      testProguardFiles("proguard-test-rules.pro")
      proguardFile("proguard-instrumentation-rules.pro")
      // Release has no signing config unless key.properties exists, which would leave
      // this variant unsigned and uninstallable in CI.
      signingConfig = signingConfigs.getByName("debug")
      // Plugin subprojects only publish debug and release variants.
      matchingFallbacks += listOf("debug", "release")
      ndk {
        debugSymbolLevel = "NONE"
      }
    }
  }

  // Instrumentation normally runs against `debug`; the R8 reachability gate opts into the
  // minified variant with -Pplezy.testBuildType=minified. Only one build type can host
  // androidTest, and the existing playback suites need media3 builder APIs the app itself
  // never calls — which R8 legitimately shrinks — so they stay on debug.
  testBuildType = (findProperty("plezy.testBuildType") as String?) ?: "debug"

  // These assets already carry XZ integrity checks and compression. Avoid a
  // second ZIP layer when the runtime streams them with a bounded dictionary.
  androidResources { noCompress += "xz" }

  packaging {
    jniLibs {
      // AGP sets extractNativeLibs together with compression. The release wrapper
      // opts standalone APKs in, leaving Play bundle packaging at its default.
      if (System.getenv("AMAZON") != null ||
        providers.gradleProperty("pleazyngCompressApkJni").orNull?.toBooleanStrict() == true
      ) {
        useLegacyPackaging = true
      }
      // pickFirst only suppresses the duplicate libc++ merge error; the
      // sourceSets rule below makes the runtime the mpv-android AAR carries
      // (the one libmpv was linked against) win for std::from_chars<float>,
      // while older native consumers remain ABI-compatible.
      pickFirsts.add("lib/*/libc++_shared.so")
      if (automotiveMediaBuild) {
        @Suppress("UNCHECKED_CAST")
        excludes.addAll(automotiveProfile["excludedJniLibraries"] as List<String>)
      }
    }
    resources {
      // Bouncy Castle publishes the same license text in bcprov, bcpkix, and
      // bcutil. Keep one copy in the APK instead of dropping the notice.
      pickFirsts.add("META-INF/LICENSE.md")
    }
  }

  sourceSets {
    getByName("androidTest") {
      // AGP 9 rejects Provider instances in the legacy SourceSet API. The
      // matching mergeAndroidTestAssets task explicitly depends on the Sync
      // producer below, so resolving this directory does not lose its ordering.
      assets.srcDir(subtitleGeometryTestAssetsDir.get().asFile)
    }
    getByName("main") {
      // PROJECT-scope jniLibs merge ahead of subprojects/AARs, so dependency
      // order cannot accidentally select an older libc++ copy. The directory
      // is extractMpvNatives' output (the AAR's 16 KB-capable libc++), wired
      // below via the JniLibFolders dependency.
      jniLibs.srcDir(mpvLibcxxJniDir)
      java.srcDir(if (automotiveMediaBuild) "src/automotiveMedia/kotlin" else "src/fullMedia/kotlin")
      if (automotiveMediaBuild) {
        java.srcDir(layout.buildDirectory.dir("generated/automotivePlugins").get().asFile)
      } else {
        jniLibs.srcDir(File(rootDir, "../build/visualizer-native/jniLibs"))
        assets.srcDir(File(rootDir, "../build/visualizer-native/assets"))
        jniLibs.srcDir(File(androidLiteRtRuntimeDir, "jniLibs"))
        assets.srcDir(androidLiteRtModelAssetsDir)
        assets.srcDir(File(androidLiteRtRuntimeDir, "assets"))
        // QAIRT files remain in the private SDK and are copied into this staged
        // tree only when QAIRT_SDK_ROOT is supplied by the build environment.
        if (qairtSdkRoot != null) {
          jniLibs.srcDir(File(androidAnvilRuntimeDir, "jniLibs"))
        }
        if (qairtSdkRoot != null || androidAnvilContextsRoot != null) {
          assets.srcDir(File(androidAnvilRuntimeDir, "assets"))
        }
      }
    }
  }

  lint {
    // Enforce the app-owned minSdk boundary without auditing upstream AndroidX.
    checkDependencies = false
    if (providers.gradleProperty("pleazyngFullAndroidLint").isPresent) {
      warningsAsErrors = true
      baseline = file("lint-baseline.xml")
    } else {
      checkOnly += setOf("NewApi")
    }
  }

  // Each CMake ABI produces its own receipt. The asset stage keeps one
  // complete common source tree and only the requested ABI receipts.
  if (!automotiveMediaBuild) {
    buildTypes.configureEach {
      val variant = name.replaceFirstChar { it.uppercase() }
      val noticesDir = layout.buildDirectory.dir("generated/rommNotices/$name").get().asFile
      val stagedDir = layout.buildDirectory.dir("generated/rommNoticeAssets/$name").get().asFile
      val stageNotices = tasks.register<Exec>("stage${variant}RommNotices") {
        val script = rootProject.file("../scripts/games/stage_android_romm_notices.py")
        inputs.file(script)
        inputs.dir(noticesDir)
        inputs.property("abis", androidPackageAbis.sorted())
        outputs.dir(stagedDir)
        dependsOn(tasks.matching { it.name == "externalNativeBuild$variant" })
        val python = if (System.getProperty("os.name").lowercase().contains("windows")) "python" else "python3"
        commandLine(
          python,
          script.absolutePath,
          "--input",
          noticesDir.absolutePath,
          "--output",
          stagedDir.absolutePath,
          "--abis",
          androidPackageAbis.sorted().joinToString(",")
        )
      }
      externalNativeBuild.cmake.arguments.add("-DPLEZY_ROMM_NOTICES_ROOT=${noticesDir.absolutePath}")
      sourceSets.maybeCreate(name).assets.srcDir(stagedDir)
      tasks.matching { it.name == "merge${variant}Assets" }.configureEach { dependsOn(stageNotices) }
    }
  }
}

androidComponents {
  onVariants(selector().all()) { variant ->
    val prepareAssets = tasks.register<PrepareAndroidPackageAssets>(
      "prepare${variant.name.replaceFirstChar { it.uppercase() }}PackageAssets"
    ) {
      // The Flutter Gradle plugin copies its assets directly into the merged
      // assets tree. Declare that producer explicitly so Gradle 9 does not
      // reject the transform for reading another task's output out of order.
      dependsOn("copyFlutterAssets${variant.name.replaceFirstChar { it.uppercase() }}")
      script.set(packageProfileScript)
      supportFiles.from(
        androidProfileFile,
        rootProject.file("../scripts/packaging/native_flutter_assets.py"),
        rootProject.file("../scripts/apple/optimize_ios_bundle.py")
      )
      automotive.set(automotiveMediaBuild)
      // JVM/native-only tests deliberately exclude compileFlutterBuildDebug.
      // The existing guarded validation property cannot relax release output.
      nativeValidation.set(skipAndroidLiteRtProductionAssetsForValidation && variant.buildType == "debug")
      python.set(packageProfilePython)
    }
    variant.artifacts.use(prepareAssets)
      .wiredWithDirectories(PrepareAndroidPackageAssets::mergedAssets, PrepareAndroidPackageAssets::packagedAssets)
      .toTransform(SingleArtifact.ASSETS)
  }
}

// BackgroundWorkDiagnostics routes users to background_downloader's private
// notification channel. Fail the build if an upstream ref changes that ID.
val verifyBackgroundDownloaderNotificationChannel = tasks.register("verifyBackgroundDownloaderNotificationChannel") {
  val expectedChannelId = "background_downloader"
  val downloaderProject = rootProject.findProject(":background_downloader")
  val notificationsSource = downloaderProject?.projectDir?.resolve(
    "src/main/kotlin/com/bbflight/background_downloader/Notifications.kt"
  )
  notificationsSource?.let(inputs::file)
  doLast {
    if (notificationsSource == null) {
      logger.lifecycle("Skipping downloader channel verification: Flutter plugin project is not configured")
      return@doLast
    }
    val actualChannelId = Regex(
      """private const val notificationChannelId\s*=\s*"([^"]+)""""
    ).find(notificationsSource.readText())?.groupValues?.get(1)
      ?: throw GradleException("Could not locate background_downloader's notification channel ID")
    if (actualChannelId != expectedChannelId) {
      throw GradleException(
        "background_downloader channel ID changed from $expectedChannelId to $actualChannelId; " +
          "update BackgroundWorkDiagnostics and its tests"
      )
    }
  }
}
tasks.named("preBuild").configure {
  dependsOn(verifyBackgroundDownloaderNotificationChannel)
}

kotlin {
  compilerOptions {
    jvmTarget.set(JvmTarget.JVM_17)
  }
}

// All APK/AAB entrypoints, including instrumentation package jobs, stage the
// same pinned runtime before Gradle snapshots assets and native libraries.
val stageMilkRustRuntime by tasks.registering(Exec::class) {
  group = "build"
  workingDir(rootProject.file(".."))
  doFirst {
    val localProperties = Properties()
    val localFile = rootProject.file("local.properties")
    if (localFile.isFile) localFile.inputStream().use { localProperties.load(it) }
    val sdkRoot = System.getenv("ANDROID_HOME") ?: localProperties.getProperty("sdk.dir")
      ?: throw GradleException("The pinned Android SDK is required for MilkRust")
    commandLine(
      "python3", "scripts/visualizer/build_runtime.py", "--platform", "android",
      "--architectures", milkRustAbis.joinToString(","),
      "--ndk", File(sdkRoot, "ndk/29.0.14206865").absolutePath,
      "--output", "build/visualizer-native"
    )
  }
}

flutter {
  source = "../.."
}

tasks.matching { it.name.contains("CMake") || it.name.contains("externalNative") }.configureEach {
  dependsOn(prepareMpvFfmpegDevelopment)
  if (!automotiveMediaBuild) {
    dependsOn(downloadLibdovi)
    if (!skipAndroidLiteRtProductionAssetsForValidation) dependsOn(stageAndroidLiteRtArtifacts)
  }
}

tasks.matching { it.name.startsWith("pre") && it.name.endsWith("Build") }.configureEach {
  dependsOn(prepareMpvFfmpegDevelopment)
}
// Gradle snapshots jniLibs source dirs before task execution; this keeps the
// extracted libc++ directory present during input discovery.
tasks.matching { it.name.startsWith("merge") && it.name.endsWith("JniLibFolders") }.configureEach {
  dependsOn(extractMpvNatives)
  if (!automotiveMediaBuild) {
    dependsOn(stageMilkRustRuntime, stageAndroidAnvilRuntime)
    if (!skipAndroidLiteRtProductionAssetsForValidation) dependsOn(stageAndroidLiteRtArtifacts)
  }
}
tasks.matching { it.name.startsWith("merge") && it.name.endsWith("Assets") }.configureEach {
  if (name.endsWith("AndroidTestAssets")) {
    dependsOn(prepareSubtitleGeometryTestAssets)
  }
  if (!automotiveMediaBuild) {
    dependsOn(stageMilkRustRuntime, stageAndroidAnvilRuntime, stageAndroidLiteRtModels)
    if (!skipAndroidLiteRtProductionAssetsForValidation) dependsOn(stageAndroidLiteRtArtifacts)
  }
  val variantName = name.removePrefix("merge").removeSuffix("Assets")
  dependsOn(tasks.matching { it.name == "externalNativeBuild$variantName" })
}

dependencies {
  // Pure-Java bounded streaming decoder; contains no per-ABI native payload.
  implementation("org.tukaani:xz:1.13")
  // The full distribution keeps bundled, offline OCR. The dedicated media
  // profile has no publication reader and does not compile its OCR registration.
  if (!automotiveMediaBuild) {
    implementation("com.google.mlkit:text-recognition:16.0.1")
    implementation("com.google.mlkit:text-recognition-chinese:16.0.1")
    implementation("com.google.mlkit:text-recognition-devanagari:16.0.1")
    implementation("com.google.mlkit:text-recognition-japanese:16.0.1")
    implementation("com.google.mlkit:text-recognition-korean:16.0.1")
  }
  // Match flutter_chrome_cast: update the acknowledged item without loading a new queue.
  implementation("com.google.android.gms:play-services-cast-framework:21.5.0")
  // Compile the shared runtime against the Play API, but package its delivery
  // client only in Google Play App Bundle builds.
  compileOnly("com.google.android.play:ai-delivery:0.1.1-alpha01")
  if (playAiPacksBuild) implementation("com.google.android.play:ai-delivery:0.1.1-alpha01")
  coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")

  // mpv-build's mpv-android library: libmpv, FFmpeg and the JNI glue with
  // its Kotlin API (com.edde746.mpv).
  implementation(mpvAarDependency)
  mpvAarNatives(mpvAarDependency)
  implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.11.0")

  // Android TV Watch Next integration
  implementation("androidx.tvprovider:tvprovider:1.1.0")

  // Only used to cancel the legacy periodic shelf refresh job (2.13.0's
  // removed ShelfRefreshWorker) that WorkManager persisted on updated
  // devices. Same version background_downloader pins, so the merged
  // classpath stays coherent.
  implementation("androidx.work:work-runtime-ktx:2.11.0")

  // Media3 ExoPlayer for Android
  implementation("androidx.media3:media3-decoder:$media3Version")
  implementation("androidx.media3:media3-exoplayer:$media3Version")
  implementation("androidx.media3:media3-exoplayer-hls:$media3Version")
  implementation("androidx.media3:media3-exoplayer-dash:$media3Version")
  implementation("androidx.media3:media3-exoplayer-smoothstreaming:$media3Version")
  implementation("androidx.media3:media3-exoplayer-rtsp:$media3Version")
  // ExoPlayer's GPU frame-effects pipeline (used for opt-in Lanczos upscaling).
  implementation("androidx.media3:media3-effect:$media3Version")
  implementation("androidx.media3:media3-ui:$media3Version")
  implementation("androidx.media3:media3-common:$media3Version")
  implementation("androidx.media:media:1.6.0")

  // Cronet for HTTP/2 multiplexing + better connection management
  implementation("androidx.media3:media3-datasource-cronet:$media3Version")
  implementation("org.chromium.net:cronet-embedded:500.1.0")

  // Keeping libass in-project lets its static core share the app's native
  // packaging rules.
  implementation(project(":libass"))

  // Settings includes both receivers in ordinary builds. Including a Gradle
  // project alone does not package its classes, activities, or native libraries.
  if (rootProject.findProject(":moonlight") != null) {
    implementation(project(":moonlight"))
    implementation(project(":steam"))
  }

  testImplementation("junit:junit:4.13.2")
  // Real android.util.* implementations for tests exercising media3 classes
  // (MatroskaExtractor uses SparseArray, which is a no-op stub on plain JVM)
  testImplementation("org.robolectric:robolectric:4.18.1")
  testImplementation("androidx.work:work-testing:2.11.0")
  androidTestImplementation("androidx.test:runner:1.7.0")
  androidTestImplementation("androidx.test.ext:junit:1.3.0")
}
