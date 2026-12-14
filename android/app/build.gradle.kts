import java.util.Properties

/** 서명 키 정보는 저장소 밖 (~/.aide-android/keystore.properties) — 없으면 release 는 서명 안 됨 */
val keyProps = Properties().apply {
    val f = File(System.getProperty("user.home"), ".aide-android/keystore.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}

/**
 * 푸시(FCM) 설정: app/google-services.json 이 있으면 그 값을 BuildConfig 에 넣는다 (git 에 안 넣음).
 * google-services 플러그인은 파일이 없으면 빌드가 깨져서 안 쓴다 — 없으면 푸시만 꺼진 앱이 된다.
 */
val fcm: Map<String, String> = run {
    val f = file("google-services.json")
    if (!f.exists()) return@run emptyMap()
    @Suppress("UNCHECKED_CAST")
    val j = groovy.json.JsonSlurper().parse(f) as Map<String, Any?>
    val info = j["project_info"] as Map<String, Any?>
    val client = (j["client"] as List<Map<String, Any?>>).first {
        ((it["client_info"] as Map<String, Any?>)["android_client_info"] as Map<String, Any?>)["package_name"] == "app.aide.mobile"
    }
    mapOf(
        "FCM_PROJECT_ID" to info["project_id"].toString(),
        "FCM_SENDER_ID" to info["project_number"].toString(),
        "FCM_APP_ID" to (client["client_info"] as Map<String, Any?>)["mobilesdk_app_id"].toString(),
        "FCM_API_KEY" to ((client["api_key"] as List<Map<String, Any?>>).first()["current_key"]).toString(),
    )
}

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
}

android {
    namespace = "app.aide.mobile"
    compileSdk { version = release(37) }

    defaultConfig {
        applicationId = "app.aide.mobile"
        minSdk = 29
        targetSdk = 37
        versionCode = 2
        versionName = "1.4.0"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        for (k in listOf("FCM_PROJECT_ID", "FCM_SENDER_ID", "FCM_APP_ID", "FCM_API_KEY"))
            buildConfigField("String", k, "\"${fcm[k] ?: ""}\"")
    }
    signingConfigs {
        if (keyProps.isNotEmpty()) create("release") {
            storeFile = File(keyProps.getProperty("storeFile"))
            storePassword = keyProps.getProperty("storePassword")
            keyAlias = keyProps.getProperty("keyAlias")
            keyPassword = keyProps.getProperty("keyPassword")
        }
    }
    buildTypes {
        release {
            if (keyProps.isNotEmpty()) signingConfig = signingConfigs.getByName("release")
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    buildFeatures { compose = true; buildConfig = true }
    testOptions { unitTests.all { it.systemProperty("vectors", rootProject.projectDir.parentFile.resolve("Tests/AideCoreTests/Fixtures/remote-vectors.json").path) } }
}

dependencies {
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.okhttp)
    implementation(libs.kotlinx.coroutines.android)
    implementation(libs.androidx.lifecycle.process)
    implementation(libs.camera.camera2)
    implementation(libs.camera.lifecycle)
    implementation(libs.camera.view)
    implementation(libs.mlkit.barcode)
    implementation(libs.androidx.biometric)
    implementation(platform(libs.firebase.bom))
    implementation(libs.firebase.messaging)
    implementation("androidx.concurrent:concurrent-futures-ktx:1.2.0")   // 테스트 라이브러리와 버전 맞춤
    testImplementation(libs.junit)
    testImplementation(libs.mockwebserver)
    testImplementation(libs.kotlinx.coroutines.test)
    androidTestImplementation(platform(libs.androidx.compose.bom))
    androidTestImplementation(libs.androidx.compose.ui.test.junit4)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.ext.junit)
    androidTestImplementation("androidx.test.espresso:espresso-core:3.7.0")   // 새 안드로이드에서 옛 Espresso 는 InputManager 오류
    debugImplementation(libs.androidx.compose.ui.test.manifest)
}
