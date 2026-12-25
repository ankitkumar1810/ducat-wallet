# Android & iOS Build Settings Checklist

After running `flutter create . --org com.ducat.wallet --project-name ducat_wallet` (do **not** change these flags — they keep the `applicationId` as `com.ducat.wallet.ducat_wallet` so Android updates work in-place):

## Android (`android/app/build.gradle.kts` or `android/app/build.gradle`)
1. Set **`minSdk = 23`** (required by `flutter_secure_storage` v10 for Keystore encryption).
   - Kotlin DSL (`build.gradle.kts`):
     ```kotlin
     defaultConfig {
         applicationId = "com.ducat.wallet.ducat_wallet"
         minSdk = 23
         targetSdk = flutter.targetSdkVersion
         versionCode = flutter.versionCode
         versionName = flutter.versionName
     }
     ```
   - Groovy (`build.gradle`):
     ```groovy
     defaultConfig {
         applicationId "com.ducat.wallet.ducat_wallet"
         minSdkVersion 23
         targetSdkVersion flutter.targetSdkVersion
         versionCode flutterVersionCode.toInteger()
         versionName flutterVersionName
     }
     ```
2. Replace `android/app/src/main/AndroidManifest.xml` with `platform_config/AndroidManifest.xml` (sets app label **My Wallet**, `CAMERA` permission, and `android:allowBackup="false"` so sensitive IDs are not auto-backed up).

## iOS (`ios/Runner/Info.plist` & `ios/Podfile`)
1. Add the keys from `platform_config/ios_info_plist_keys.xml` inside `<dict>` of `ios/Runner/Info.plist`.
2. In `ios/Podfile`, ensure platform target is at least iOS 13.0:
   ```ruby
   platform :ios, '13.0'
   ```
3. Run `flutter pub get` (and on macOS `cd ios && pod install`).
