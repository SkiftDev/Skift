import java.io.File
import java.io.FileInputStream
import java.net.HttpURLConnection
import java.net.URI
import java.nio.file.AtomicMoveNotSupportedException
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.security.MessageDigest
import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

val discordAar = file("libs/discord_partner_sdk.aar")
val localProperties = Properties().apply {
    rootProject.file("local.properties").inputStream().use { load(it) }
}
val discordId = (providers.gradleProperty("discordApplicationId").orNull
    ?: localProperties.getProperty("discordApplicationId")
    ?: System.getenv("DISCORD_APPLICATION_ID"))?.trim()?.toLongOrNull() ?: 0L
val hasDiscordSdk = discordAar.isFile && discordId > 0

android {
    buildFeatures {
        prefab = hasDiscordSdk
        buildConfig = true
    }
    sourceSets.getByName("main") {
        java.srcDir(if (hasDiscordSdk) "src/discord/kotlin" else "src/noDiscord/kotlin")
    }
    namespace = "com.skift.app"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.skift.app"
        buildConfigField("long", "DISCORD_APPLICATION_ID", "${discordId}L")
        minSdk = 24
        targetSdk = 35
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        resourceConfigurations += listOf("en")

        externalNativeBuild {
            cmake {
                arguments += "-DANDROID_STL=c++_static"
                arguments += "-DLARRBI_DISCORD=" + if (hasDiscordSdk) "ON" else "OFF"
            }
        }
    }

    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
            version = "3.22.1"
        }
    }

    buildTypes {
        debug {
            if (project.hasProperty("phase2Probe")) applicationIdSuffix = ".phase2probe"
        }
        release {
            // Configure a production keystore in android/key.properties before Play Store release.
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )

            // Match native CMake/AAR ABIs to the requested release target so unused
            // ABIs (e.g. x86_64/armeabi-v7a) are not bundled into arm64-only APKs.
            val isSplitPerAbi = project.findProperty("split-per-abi")?.toString().equals("true", ignoreCase = true)
            if (!isSplitPerAbi) {
                val targetPlatforms = project.findProperty("target-platform")
                    ?.toString()
                    ?.split(",")
                    ?.map { it.trim() }
                    ?.filter { it.isNotEmpty() }
                    .orEmpty()
                val platformToAbi = mapOf(
                    "android-arm" to "armeabi-v7a",
                    "android-arm64" to "arm64-v8a",
                    "android-x64" to "x86_64",
                )
                val requestedAbis = targetPlatforms.mapNotNull { platformToAbi[it] }.distinct()
                val isBundleTask = gradle.startParameter.taskNames.any { it.contains("bundle", ignoreCase = true) }
                val releaseAbis = when {
                    requestedAbis.isNotEmpty() -> requestedAbis
                    isBundleTask -> listOf("arm64-v8a", "armeabi-v7a")
                    else -> listOf("arm64-v8a")
                }
                ndk {
                    abiFilters.clear()
                    abiFilters.addAll(releaseAbis)
                }
                externalNativeBuild {
                    cmake {
                        abiFilters.clear()
                        abiFilters.addAll(releaseAbis)
                    }
                }
            }
        }
    }

    if (project.hasProperty("phase2Probe")) {
        sourceSets.getByName("debug") {
            java.srcDir("src/phase2Probe/kotlin")
            manifest.srcFile("src/phase2Probe/AndroidManifest.xml")
        }
    }

    packaging {
        jniLibs {
            // DEFLATE-compress native .so libraries inside the APK to cut download size
            // (~22.6 MB saved on arm64-v8a alone).
            useLegacyPackaging = true
        }
    }

    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

androidComponents {
    onVariants(selector().withBuildType("release")) { variant ->
        val isSplitPerAbi = project.findProperty("split-per-abi")?.toString().equals("true", ignoreCase = true)
        if (!isSplitPerAbi) {
            val targetPlatforms = project.findProperty("target-platform")
                ?.toString()
                ?.split(",")
                ?.map { it.trim() }
                ?.filter { it.isNotEmpty() }
                .orEmpty()
            val platformToAbi = mapOf(
                "android-arm" to "armeabi-v7a",
                "android-arm64" to "arm64-v8a",
                "android-x64" to "x86_64",
            )
            val requestedAbis = targetPlatforms.mapNotNull { platformToAbi[it] }.distinct()
            val isBundleTask = gradle.startParameter.taskNames.any { it.contains("bundle", ignoreCase = true) }
            val releaseAbis = when {
                requestedAbis.isNotEmpty() -> requestedAbis
                isBundleTask -> listOf("arm64-v8a", "armeabi-v7a")
                else -> listOf("arm64-v8a")
            }.toSet()
            listOf("armeabi-v7a", "arm64-v8a", "x86", "x86_64")
                .filterNot { it in releaseAbis }
                .forEach { abi ->
                    variant.packaging.jniLibs.excludes.add("lib/$abi/**")
                }
        }
    }
}

flutter {
    source = "../.."
}

/*
 * Direct USB DAC native engine (`dev.usbdac:usbdac:0.2.6`, Rust `usbdac-core`,
 * GPL-3.0-only) — also used by ReChord v1.32.0.
 * Cached in Gradle's user home (or optional `android/app/libs/usbdac-0.2.6.aar`)
 * and verified against the official v0.2.6 SHA256SUMS digest.
 */
val usbdacVersion = "0.2.6"
val usbdacSha256 = "2bbce2fd2053e10df6a673b798245039d3b5f4285d6eaa58a99a50fe860b8fd5"
val usbdacUrl = "https://github.com/johnneerdael/usbdac/releases/download/v$usbdacVersion/usbdac-$usbdacVersion.aar"
val usbdacAar: File = run {
    fun sha256Of(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        FileInputStream(file).use { input ->
            val buf = ByteArray(64 * 1024)
            while (true) {
                val read = input.read(buf)
                if (read <= 0) break
                digest.update(buf, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }
    val localCopy = file("libs/usbdac-$usbdacVersion.aar")
    val cachedCopy = File(gradle.gradleUserHomeDir, "caches/skift-deps/usbdac-$usbdacVersion.aar")
    val target = if (localCopy.isFile) localCopy else cachedCopy
    if (!target.isFile || sha256Of(target) != usbdacSha256) {
        if (gradle.startParameter.isOffline) {
            throw GradleException(
                "Missing or invalid usbdac-$usbdacVersion.aar in offline mode (expected $target with SHA-256 $usbdacSha256).",
            )
        }
        target.parentFile.mkdirs()
        val temp = File.createTempFile("usbdac-", ".part", target.parentFile)
        try {
            val conn = (URI(usbdacUrl).toURL().openConnection() as HttpURLConnection).apply {
                connectTimeout = 15_000
                readTimeout = 30_000
                instanceFollowRedirects = true
            }
            try {
                val status = conn.responseCode
                if (status != HttpURLConnection.HTTP_OK) {
                    throw GradleException("Failed to download usbdac-$usbdacVersion.aar (HTTP $status) from $usbdacUrl")
                }
                conn.inputStream.use { input ->
                    temp.outputStream().use { output -> input.copyTo(output) }
                }
            } finally {
                conn.disconnect()
            }
            val actual = sha256Of(temp)
            if (actual != usbdacSha256) {
                temp.delete()
                throw GradleException(
                    "SHA-256 mismatch for usbdac-$usbdacVersion.aar: expected $usbdacSha256, got $actual",
                )
            }
            try {
                Files.move(
                    temp.toPath(),
                    target.toPath(),
                    StandardCopyOption.ATOMIC_MOVE,
                    StandardCopyOption.REPLACE_EXISTING,
                )
            } catch (_: AtomicMoveNotSupportedException) {
                Files.move(
                    temp.toPath(),
                    target.toPath(),
                    StandardCopyOption.REPLACE_EXISTING,
                )
            }
        } catch (error: Exception) {
            temp.delete()
            if (target.isFile && sha256Of(target) == usbdacSha256) return@run target
            throw error
        }
    }
    target
}

dependencies {
    if (hasDiscordSdk) implementation(files(discordAar))
    implementation(files(usbdacAar))
    implementation("androidx.media3:media3-exoplayer:1.9.2")
    implementation("androidx.media3:media3-exoplayer-hls:1.9.2")
    implementation("androidx.media3:media3-datasource-okhttp:1.9.2")
    implementation("androidx.webkit:webkit:1.12.1")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.8.1")
    // Skift exact YouTube Music extraction stack: InnerTubeX + Ktor + OkHttp
    implementation("io.ktor:ktor-client-core:3.6.0")
    implementation("io.ktor:ktor-client-okhttp:3.6.0")
    implementation("io.ktor:ktor-client-content-negotiation:3.6.0")
    implementation("io.ktor:ktor-serialization-kotlinx-json:3.6.0")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.12.0")
    implementation("com.github.MetrolistGroup.innertubex:innertubex-android:v0.13.2")
    compileOnly("de.robv.android.xposed:api:82")
    testImplementation("junit:junit:4.13.2")
}
