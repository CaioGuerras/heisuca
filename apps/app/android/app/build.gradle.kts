import java.io.FileInputStream
import java.util.Properties
import java.util.UUID
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
  id("com.android.application")
  id("kotlin-android")
  // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
  id("dev.flutter.flutter-gradle-plugin")
}

apply(from = rootProject.file("gradle/native-artifacts.gradle.kts"))

@Suppress("UNCHECKED_CAST")
val verifySha256 = extra["verifySha256"] as (File, String, String) -> Unit

@Suppress("UNCHECKED_CAST")
val promoteDirectory = extra["promoteDirectory"] as (File, File) -> Unit

// The in-project :libmpv module owns the mpv-build pin (repo-root
// mpv-build.lock.json assets + checksums, plus the heisuca.localMpvDir/
// HEISUCA_LOCAL_MPV_DIR escape hatch) and extracts the per-ABI tarballs'
// prebuilt native libraries. This file reads FFmpeg .so files from both native
// output trees for the Media3 adapter link step, and packages the libc++ runtime
// at PROJECT scope below.
val libmpvBuildDir = project(":libmpv").layout.buildDirectory.dir("libmpv").get().asFile
val libmpvNativeJniDir = File(libmpvBuildDir, "native/jni")
val libmpvNativeImportedDir = File(libmpvBuildDir, "native/imported")
val libmpvLibcxxJniDir = File(libmpvBuildDir, "libcxx/jni")

val media3Version = "1.11.0"
val mpvFfmpegVersion = "8.0.1"
val mpvFfmpegSourceSha256 = "05ee0b03119b45c0bdb4df654b96802e909e0a752f72e4fe3794f487229e5a41"
val mpvFfmpegSourceUrl = "https://ffmpeg.org/releases/ffmpeg-$mpvFfmpegVersion.tar.xz"
// Origens do tarball, na ordem de tentativa. Qualquer uma só vale se o sha256 acima conferir.
// Espelho primeiro (CaioGuerras/heisuca-deps): ffmpeg.org caiu nos runners em 01, 03 e 06/11.
val mpvFfmpegMirrorUrl =
  "https://github.com/CaioGuerras/heisuca-deps/releases/download/deps-2026-11/ffmpeg-$mpvFfmpegVersion.tar.xz"
val mpvFfmpegSourceUrls = listOf(mpvFfmpegMirrorUrl, mpvFfmpegSourceUrl)
val mpvFfmpegDevelopmentDir = layout.buildDirectory.dir("libmpv-ffmpeg-development").get().asFile

// Build the Media3 JNI adapter against the same shared FFmpeg libraries that
// libmpv packages. Headers are pinned to libmpv's FFmpeg version and remain
// build-only; the APK contains one FFmpeg implementation for both players.
val prepareMpvFfmpegDevelopment = tasks.register("prepareMpvFfmpegDevelopment") {
  dependsOn(":libmpv:extractLibmpvNative")
  val manifest = File(mpvFfmpegDevelopmentDir, ".manifest")
  val targetAbi = project.findProperty("targetAbi") as String?
  val abis = if (!targetAbi.isNullOrBlank()) listOf(targetAbi) else listOf("arm64-v8a", "armeabi-v7a", "x86", "x86_64")
  val libraries = listOf("avcodec", "avutil", "swresample")
  inputs.dir(libmpvNativeJniDir)
  inputs.dir(libmpvNativeImportedDir)
  inputs.property("ffmpegVersion", mpvFfmpegVersion)
  inputs.property("sourceUrl", mpvFfmpegSourceUrl)
  inputs.property("sourceSha256", mpvFfmpegSourceSha256)
  outputs.files(
    abis.flatMap { abi ->
      libraries.map { library -> File(mpvFfmpegDevelopmentDir, "native/$abi/lib$library.so") }
    }
  )
  outputs.files(
    File(mpvFfmpegDevelopmentDir, "include/libavcodec/avcodec.h"),
    File(mpvFfmpegDevelopmentDir, "include/libavutil/avconfig.h"),
    File(mpvFfmpegDevelopmentDir, "include/libswresample/swresample.h"),
    manifest
  )
  doLast {
    val staging = File(
      mpvFfmpegDevelopmentDir.parentFile,
      "${mpvFfmpegDevelopmentDir.name}.staging-${UUID.randomUUID()}"
    )
    try {
      val sourceArchive = File(staging, "ffmpeg-$mpvFfmpegVersion.tar.xz")
      val includeDir = File(staging, "include")
      val nativeDir = File(staging, "native")
      staging.mkdirs()
      // ffmpeg.org cai ou demora nos runners (01, 03 e 06/11: 5 builds do vigia do mpv falharam aqui).
      // O curl --retry só cobre erro de transporte; um arquivo truncado ou servido por engano passava
      // direto e só o sha256 reclamava. Por isso cada tentativa baixa E confere o sha256, e uma falha
      // numa origem não impede as seguintes.
      var downloaded = false
      var lastDownloadError: Exception? = null
      for (url in mpvFfmpegSourceUrls) {
        for (attempt in 1..3) {
          try {
            providers.exec {
              commandLine(
                "curl", "-sSfL", "--retry", "3", "--retry-all-errors", "--retry-delay", "10",
                "--connect-timeout", "30", "--max-time", "300", url, "-o", sourceArchive.absolutePath
              )
            }.result.get().assertNormalExitValue()
            verifySha256(sourceArchive, mpvFfmpegSourceSha256, "FFmpeg $mpvFfmpegVersion source")
            downloaded = true
            break
          } catch (error: Exception) {
            lastDownloadError = error
            sourceArchive.delete()
            logger.warn("FFmpeg $mpvFfmpegVersion: tentativa $attempt/3 em $url falhou: ${error.message}")
            if (attempt < 3) Thread.sleep(15_000)
          }
        }
        if (downloaded) break
      }
      if (!downloaded) {
        throw GradleException("Failed to download FFmpeg $mpvFfmpegVersion headers", lastDownloadError)
      }

      val extractedSource = File(staging, "source").apply { mkdirs() }
      try {
        providers.exec {
          commandLine(
            "tar",
            "-xJf",
            sourceArchive.absolutePath,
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
        |/* Generated for Heisuca's little-endian Android ABIs. */
        |#ifndef AVUTIL_AVCONFIG_H
        |#define AVUTIL_AVCONFIG_H
        |#define AV_HAVE_BIGENDIAN 0
        |#define AV_HAVE_FAST_UNALIGNED 0
        |#endif /* AVUTIL_AVCONFIG_H */
        |
        """.trimMargin()
      )

      project.copy {
        from(libmpvNativeImportedDir) {
          include("*/libavcodec.so")
        }
        from(libmpvNativeJniDir) {
          include(
            "*/libavutil.so",
            "*/libswresample.so"
          )
        }
        includeEmptyDirs = false
        into(nativeDir)
      }

      val missing = abis.flatMap { abi ->
        libraries.map { library -> File(nativeDir, "$abi/lib$library.so") }
      }.filterNot(File::isFile)
      if (missing.isNotEmpty()) {
        throw GradleException(
          "the :libmpv prebuilt tree is missing FFmpeg libraries: ${missing.joinToString { it.relativeTo(staging).path }}"
        )
      }
      File(staging, ".manifest").writeText(
        "ffmpeg=$mpvFfmpegVersion\nsourceSha256=$mpvFfmpegSourceSha256\n"
      )
      sourceArchive.delete()
      extractedSource.deleteRecursively()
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
val doviBaseUrl = "https://github.com/edde746/libdovi-builds/releases/download/v$doviVersion"

val downloadLibdovi = tasks.register("downloadLibdovi") {
  val manifest = File(doviDir, ".manifest")
  inputs.property("version", doviVersion)
  inputs.property("baseUrl", doviBaseUrl)
  doviArtifacts.forEach { (abi, artifact) ->
    inputs.property("$abi.triple", artifact.first)
    inputs.property("$abi.sha256", artifact.second)
    inputs.property("$abi.sourceUrl", "$doviBaseUrl/libdovi-${artifact.first}.tar.gz")
  }
  outputs.files(doviArtifacts.keys.map { abi -> File(doviDir, "$abi/lib/libdovi.a") } + manifest)
  doLast {
    doviDir.parentFile.mkdirs()
    val staging = File(doviDir.parentFile, "${doviDir.name}.staging-${UUID.randomUUID()}")
    try {
      staging.mkdirs()
      val downloads = File(staging, ".downloads").apply { mkdirs() }
      doviArtifacts.forEach { (abi, artifact) ->
        val (triple, expectedSha256) = artifact
        val archiveName = "libdovi-$triple.tar.gz"
        val archive = File(downloads, archiveName)
        val sourceUrl = "$doviBaseUrl/$archiveName"
        try {
          providers.exec {
            commandLine("curl", "-sfL", "--retry", "5", "--retry-all-errors", "--retry-delay", "10",
              "--connect-timeout", "30", sourceUrl, "-o", archive.absolutePath)
          }.result.get().assertNormalExitValue()
        } catch (error: Exception) {
          throw GradleException("Failed to download $archiveName v$doviVersion", error)
        }
        verifySha256(archive, expectedSha256, "$archiveName v$doviVersion")

        val outDir = File(staging, "$abi/lib").apply { mkdirs() }
        try {
          providers.exec {
            commandLine("tar", "-xzf", archive.absolutePath, "-C", outDir.absolutePath)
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
        doviArtifacts.forEach { (abi, artifact) ->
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

val heisucaPreview = providers.gradleProperty("heisucaPreview").orNull == "true"
// Build da Play (AAB): pacote do app publicado e só com a chave do Heisuca (key.properties), nunca a de debug.
val heisucaLoja = providers.gradleProperty("heisucaLoja").orNull == "true"
if (heisucaLoja && heisucaPreview) throw GradleException("heisucaLoja e heisucaPreview não podem ir juntos")
if (heisucaLoja && gradle.startParameter.taskNames.any { it.contains("direct", ignoreCase = true) }) {
  throw GradleException("A build da loja exige --flavor play, sem atualizador")
}
// APK universal sem split (ex.: -PheisucaAbis=armeabi-v7a,arm64-v8a para Fire TV Stick/TV box de 32 bits): o
// --target-platform do Flutter não filtra as libs nativas dos plugins, que viriam também para x86_64.
val heisucaAbis = providers.gradleProperty("heisucaAbis").orNull
  ?.split(",")?.map { it.trim() }?.filter { it.isNotEmpty() }.orEmpty()
val heisucaAbisConhecidas = listOf("arm64-v8a", "armeabi-v7a", "x86", "x86_64")
if (!heisucaAbisConhecidas.containsAll(heisucaAbis)) throw GradleException("heisucaAbis desconhecida: $heisucaAbis")

android {
  buildFeatures { buildConfig = true }
  flavorDimensions += "distribuicao"
  productFlavors {
    create("direct") {
      dimension = "distribuicao"
      buildConfigField("boolean", "HEISUCA_ATUALIZADOR", (!heisucaLoja).toString())
    }
    create("play") {
      dimension = "distribuicao"
      // Mesmo número em todo lugar; o "p" só diz que este veio da Play Store.
      versionNameSuffix = "p"
      buildConfigField("boolean", "HEISUCA_ATUALIZADOR", "false")
    }
  }
  namespace = "app.heisuca"
  compileSdk = flutter.compileSdkVersion
  buildToolsVersion = "36.1.0"
  ndkVersion = "29.0.14206865"

  // Android Automotive OS driver-distraction state (CarUxRestrictionsManager). This is a platform
  // stub, not a shipped dependency: the classes exist only on AAOS images, so every use is guarded
  // by FEATURE_AUTOMOTIVE and the manifest declares `uses-library android.car required=false`.
  useLibrary("android.car")

  testOptions {
    // Robolectric confere as notificações com o ícone e a cor reais do app.
    unitTests.isIncludeAndroidResources = true
  }

  compileOptions {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
  }

  defaultConfig {
    applicationId = when {
      heisucaLoja -> "app.heisuca.player"
      heisucaPreview -> "app.heisuca.player.teste.home"
      else -> "app.heisuca.player.teste"
    }
    manifestPlaceholders["heisucaAppLabel"] = if (heisucaPreview) "Heisuca Teste" else "Heisuca"
    minSdk = 25 // Fire OS 6.x (API 25); :libmpv shares the same floor
    targetSdk = flutter.targetSdkVersion
    versionCode = flutter.versionCode
    versionName = flutter.versionName
    testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"

    externalNativeBuild {
      cmake {
        arguments += listOf(
          "-DDOVI_ENABLE_LIBDOVI=ON",
          "-DDOVI_LIBDOVI_PREBUILT_ROOT=${doviDir.absolutePath}",
          "-DMPV_FFMPEG_ROOT=${mpvFfmpegDevelopmentDir.absolutePath}"
        )
      }
    }

    if (System.getenv("AMAZON") != null) {
      versionCode = (flutter.versionCode ?: 0) + 3000
      ndk {
        abiFilters += listOf("armeabi-v7a", "arm64-v8a")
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
      else if (heisucaLoja) {
        throw GradleException("heisucaLoja exige android/key.properties (chave do Heisuca)")
      } else {
        signingConfig = signingConfigs.getByName("debug") // CGFLIX: APK instalável sem keystore
      }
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
    // Inherits release's minification and keep rules (the Flutter plugin has already
    // installed them by the time this block runs) but stays debuggable and debug-signed,
    // so it is an ordinary test artifact and never a publishable one. Debuggable also
    // makes the Flutter plugin treat it as debug mode, so it uses debug Dart artifacts.
    create("minified") {
      initWith(getByName("release"))
      isDebuggable = true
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

  packaging {
    jniLibs {
      // pickFirst only suppresses the duplicate libc++ merge error; the
      // sourceSets rule below makes the runtime :libmpv extracts from the
      // mpv-build tarballs win for std::from_chars<float>, while older
      // native consumers remain ABI-compatible.
      if (heisucaAbis.isEmpty()) {
        pickFirsts.add("lib/*/libc++_shared.so")
      } else {
        // pickFirst vence exclude no AGP: limitar às ABIs pedidas para o libc++ das outras sair também.
        heisucaAbis.forEach { abi -> pickFirsts.add("lib/$abi/libc++_shared.so") }
        excludes += (heisucaAbisConhecidas - heisucaAbis.toSet()).map { abi -> "lib/$abi/**" }
      }
    }
  }

  sourceSets {
    getByName("main") {
      // PROJECT-scope jniLibs merge ahead of subprojects/AARs, so dependency
      // order cannot accidentally select an older libc++ copy. The directory
      // is :libmpv's extractLibmpvNative output (the tarballs' 16 KB-capable
      // libc++), wired below via the JniLibFolders dependency.
      jniLibs.srcDir(libmpvLibcxxJniDir)
    }
  }

  lint {
    // Enforce the app-owned minSdk boundary without auditing upstream AndroidX.
    checkDependencies = false
    checkOnly += setOf("NewApi")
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

// Ao incluir recursos nos testes, o AGP também empacota os assets. O Flutter
// escreve nessa pasta depois do merge; declarar a dependência evita uma corrida.
tasks.matching { it.name.startsWith("package") && it.name.endsWith("UnitTestForUnitTest") }.configureEach {
  val variant = name.removePrefix("package").removeSuffix("UnitTestForUnitTest")
  dependsOn("copyFlutterAssets$variant")
}

kotlin {
  compilerOptions {
    jvmTarget.set(JvmTarget.JVM_17)
  }
}

flutter {
  source = "../.."
}

tasks.matching { it.name.contains("CMake") || it.name.contains("externalNative") }.configureEach {
  dependsOn(downloadLibdovi, prepareMpvFfmpegDevelopment)
}

tasks.matching { it.name.startsWith("pre") && it.name.endsWith("Build") }.configureEach {
  dependsOn(prepareMpvFfmpegDevelopment)
}
// Gradle snapshots jniLibs source dirs before task execution; this keeps the
// extracted libmpv libc++ directory present during input discovery.
tasks.matching { it.name.startsWith("merge") && it.name.endsWith("JniLibFolders") }.configureEach {
  dependsOn(":libmpv:extractLibmpvNative")
}

dependencies {
  // mpv Kotlin API + JNI glue live in-project; the prebuilt libmpv/FFmpeg .so
  // set rides along from the module's extracted mpv-build tarballs.
  implementation(project(":libmpv"))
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
  implementation("androidx.media3:media3-ui:$media3Version")
  implementation("androidx.media3:media3-common:$media3Version")

  // Cronet for HTTP/2 multiplexing + better connection management
  implementation("androidx.media3:media3-datasource-cronet:$media3Version")
  implementation("org.chromium.net:cronet-embedded:143.7445.0")

  // Keeping libass in-project lets its static core share the app's native
  // packaging rules.
  implementation(project(":libass"))

  // Correções de segurança (P5, osv-scanner 28/10/2026). As versões vulneráveis vêm
  // por transitividade e nenhuma dependência direta nossa tem versão nova que as corrija,
  // então o piso é fixado aqui. Conferir/remover quando media3 e cronet subirem sozinhos.
  constraints {
    // CVE-2024-7254 (negação de serviço no protobuf): puxado por cronet-embedded/cronet-shared.
    implementation("com.google.protobuf:protobuf-javalite:3.25.5") {
      because("CVE-2024-7254: corrigido a partir da 3.25.5 (cronet-shared traz a 3.22.3)")
    }
    // CVE-2026-102554 (guava): puxado por media3-common 1.11.0. Variante -android obrigatória.
    implementation("com.google.guava:guava:33.7.2-android") {
      because("CVE-2026-102554: corrigido na 33.7.2-android (media3-common traz a 33.3.1-android)")
    }
    // CVE-2022-2390 (play-services-basement): puxado por cronet-api via media3-datasource-cronet.
    implementation("com.google.android.gms:play-services-basement:18.0.2") {
      because("CVE-2022-2390: corrigido na 18.0.2 (cronet-api traz a 18.0.0)")
    }
  }

  testImplementation("junit:junit:4.13.2")
  // Real android.util.* implementations for tests exercising media3 classes
  // (MatroskaExtractor uses SparseArray, which is a no-op stub on plain JVM)
  testImplementation("org.robolectric:robolectric:4.16.1")
  testImplementation("androidx.work:work-testing:2.11.0")
  androidTestImplementation("androidx.test:runner:1.7.0")
  androidTestImplementation("androidx.test.ext:junit:1.3.0")
}

