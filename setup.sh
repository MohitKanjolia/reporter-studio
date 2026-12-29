#!/usr/bin/env bash
set -e
flutter create --platforms android --org com.mohitkanjolia --project-name reporterstudio .
rm -rf test
cp native/*.kt android/app/src/main/kotlin/com/mohitkanjolia/reporterstudio/
G=android/app/build.gradle.kts
grep -q media3 $G || cat >> $G <<'G'

android { defaultConfig { minSdk = 29 } }
dependencies {
    implementation("androidx.media3:media3-transformer:1.4.1")
    implementation("androidx.media3:media3-effect:1.4.1")
    implementation("androidx.media3:media3-common:1.4.1")
}
G
flutter pub get
