plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "com.akshat.encore"
    compileSdk = 35
    defaultConfig {
        applicationId = "com.akshat.encore"
        minSdk = 26
        targetSdk = 35
        versionCode = 2
        versionName = "0.2.0"
    }
    buildTypes {
        release {
            // Signed on Akshat's computer (scripts/sign-apk.py), never in CI.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
    buildFeatures { compose = true }
    // The page scripts the iPhone app uses, unchanged.
    sourceSets["main"].assets.srcDirs("src/main/assets", "../../Web")
    // The parser's tests read the iPhone app's fixtures.
    sourceSets["test"].resources.srcDirs("../../MusicCore/Tests/MusicCoreTests/Fixtures")
    // Nothing newer than minSdk is called unguarded; other findings are not looked at.
    lint {
        checkOnly += "NewApi"
        fatal += "NewApi"
    }
}

dependencies {
    implementation(platform("androidx.compose:compose-bom:2025.04.00"))
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.activity:activity-compose:1.10.1")
    implementation("androidx.webkit:webkit:1.13.0")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
}
