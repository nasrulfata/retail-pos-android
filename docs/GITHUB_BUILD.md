# Panduan GitHub Cloud Build (Tanpa Local SDK)

Project ini dirancang agar **pengguna tidak perlu menginstal Flutter SDK, Dart SDK, Android SDK, maupun Java JDK di komputer lokal**. Seluruh kompilasi, pengujian, dan pembuatan APK/AAB dilakukan oleh **GitHub Actions**.

## 1. Melihat Status Build & Test
1. Buka repository `retail-pos-android` di GitHub melalui browser.
2. Klik tab **Actions**.
3. Anda akan melihat 3 workflow:
   - **Flutter CI** (`flutter-ci.yml`): Berjalan otomatis saat Pull Request atau Push ke `main`/`development`. Menjalankan format check, `flutter analyze`, dan `flutter test`.
   - **Android Build** (`android-build.yml`): Berjalan otomatis saat Push ke `main`/`development` atau dijalankan manual via tombol **Run workflow** (`workflow_dispatch`). Menghasilkan APK & AAB.
   - **Android Release** (`android-release.yml`): Berjalan otomatis saat Anda membuat Git tag versi (misal `v1.0.0`).

## 2. Mengunduh APK & AAB Hasil Build
1. Buka tab **Actions** -> pilih workflow **Android Build**.
2. Klik run terbaru yang berstatus hijau (Success).
3. Scroll ke bagian bawah halaman ke bagian **Artifacts**.
4. Klik untuk mengunduh:
   - `retail-pos-debug-apk` (siap langsung di-install di HP/Tablet Android untuk pengujian).
   - `retail-pos-release-apk` (signed jika secrets sudah dikonfigurasi, atau unsigned release untuk pengujian internal).
   - `retail-pos-release-aab` (Android App Bundle untuk Play Store).

## 3. Membuat GitHub Release
1. Di GitHub (atau terminal git lokal), buat tag baru misal `v1.0.0`:
   ```bash
   git tag v1.0.0
   git push origin v1.0.0
   ```
2. Workflow **Android Release** akan otomatis berjalan, menjalankan test, membangun APK & AAB, lalu membuat halaman **Releases** dengan file `retail-pos-v1.0.0.apk` dan `retail-pos-v1.0.0.aab`.

## 4. Konfigurasi Android Signing (Opsional untuk Production)
Tanpa konfigurasi signing, build tetap menghasilkan APK Debug & Unsigned Release untuk pengujian. Untuk signed production APK/AAB, tambahkan 4 **Repository Secrets** di GitHub (`Settings -> Secrets and variables -> Actions`):
- `ANDROID_KEYSTORE_BASE64`: Isi file `.jks`/`.keystore` yang di-encode ke Base64.
- `ANDROID_KEYSTORE_PASSWORD`: Password keystore.
- `ANDROID_KEY_ALIAS`: Alias key di dalam keystore.
- `ANDROID_KEY_PASSWORD`: Password key alias.
