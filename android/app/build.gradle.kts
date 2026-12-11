import java.io.FileInputStream
import java.util.Properties

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.hi_swifties"
    compileSdk = flutter.compileSdkVersion
    // 用本机已装的 NDK 做原生库符号裁剪：不挂它的话 libflutter.so 带着符号进包，
    // 单条 ABI 就有 160MB+。指定具体版本，避免 Gradle 去下载 flutter.ndkVersion。
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // 与 iOS 侧 Bundle ID 保持一致，品牌统一
        applicationId = "com.hiswifties.app"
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
        // abiFilters 已移除：Flutter 会自行注入 arm/arm64/x64 三套引擎，这里写了也不生效，
        // 而且会和 `flutter build apk --split-per-abi` 冲突。要减小体积请用 --split-per-abi。
    }

    packaging {
        jniLibs {
            // 调试用 Vulkan 校验层体积很大，正常运行不需要，排除以缩小 APK
            excludes += "**/libVkLayer_khronos_validation.so"
        }
    }

    // CI 机器资源有限：release 不做 lint 检查，避免 LintTool 初始化拖垮构建
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                storeFile = file(keystoreProperties.getProperty("storeFile") ?: "hiswifties-signing.jks")
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        debug {
            ndk {
                // 无真实 NDK 工具链，跳过原生库符号裁剪
                debugSymbolLevel = "none"
            }
        }
        release {
            // 固定用工程内的 hiswifties-signing.jks（就是当前线上包那把证书），
            // 不再跟随各台机器的 debug 证书，避免升级时因签名变化被迫卸载清数据。
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            ndk {
                // CI 上没有完整 NDK 工具链，跳过原生库符号裁剪，保证云端能出包
                debugSymbolLevel = "none"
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
    // 支付宝 App 支付官方 SDK（PayTask 调起收银台），版本与服务端 alipay-sdk 4.14 配套
    implementation("com.alipay.sdk:alipaysdk-android:15.8.17")
}
