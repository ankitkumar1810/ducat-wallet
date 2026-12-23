# Ducat Wallet (Flutter — Android & iOS)

**Ducat Wallet** ek 100% free, offline aur secure student document wallet app hai jo **Android aur iPhone (iOS)** dono par chalti hai.

## Features
- **6-Digit PIN Login & Lock**
  - Pehli baar app open karne par student apna **6-digit PIN** banata aur confirm karta hai.
  - PIN plain text mein save nahi hota — random salt + multi-round SHA-256 hash ke saath **Android Keystore / iOS Keychain** (`flutter_secure_storage`) mein securely store hota hai.
  - 5 galat attempts ke baad 30-second lockout cooldown.
  - App background mein jaane par **Auto-Lock** (camera/gallery/file picker ya share sheet use karte waqt lock interrupt nahi karta).
  - Settings se **Change 6-Digit PIN** aur **Reset Wallet** available hai.
- **Supported Documents**
  - **ID Card**
  - **Aadhaar Card**
  - **PAN Card**
  - **Driving License**
  - **Other**
- **Image & PDF Support**
  - Camera se photo kheench kar save karein.
  - Gallery se image select karein (`JPG`, `JPEG`, `PNG`, `WEBP`, `HEIC`, `HEIF`).
  - File picker se `PDF` ya Image select karein.
  - In-app **Image Viewer** (pinch-to-zoom) aur native **PDF Viewer** (page counter ke saath).
  - Rename, Share, aur Delete options.
- **100% Free Local App Storage**
  - Koi Firebase, cloud server, paid database ya subscription use nahi hota.
  - Saari files app ke private sandbox directory (`getApplicationDocumentsDirectory()/ducat_wallet/files/`) mein save aur wahin se fetch hoti hain.
  - Metadata `wallet_index.json` mein relative filenames ke saath save hota hai (isliye iOS app update hone par bhi files break nahi hoti).
  - **Android `allowBackup="false"`** aur **iOS File Sharing disabled** rakha gaya hai taaki sensitive IDs private rahein.
- **Strict Storage Limits**
  - Maximum **10 files** store ho sakti hain (UI + storage service dono mein enforced).
  - Koi bhi single file **50 MB** se badi save nahi hogi (`50 * 1024 * 1024` bytes limit).

## Folder Structure
```
ducat_wallet/
├── pubspec.yaml
├── analysis_options.yaml
├── codemagic.yaml                  # Mac ke bina cloud iOS/Android build ke liye
├── platform_config/
│   ├── AndroidManifest.xml         # App name, camera permission, allowBackup="false"
│   ├── ios_info_plist_keys.xml     # Camera & Photos usage descriptions
│   └── setup_checklist.md          # minSdk 23 & iOS 13 checklist
└── lib/
    ├── main.dart                   # App entry + auto-lock lifecycle observer
    ├── core/
    │   ├── constants.dart          # Limits (10 files, 50 MB), extensions, formatters
    │   └── theme.dart              # Indigo + Teal Material 3 theme
    ├── models/
    │   └── wallet_document.dart    # Categories & WalletDocument JSON model
    ├── services/
    │   ├── pin_service.dart        # Secure salted SHA-256 PIN + lockout
    │   └── document_storage_service.dart  # Private local storage + atomic index
    ├── screens/
    │   ├── pin_screen.dart         # Setup / Unlock / Change 6-digit PIN UI
    │   ├── home_screen.dart        # Dashboard, quota card, quick tiles, list
    │   ├── add_document_sheet.dart # Camera / Gallery / PDF picker & validation
    │   ├── document_viewer_screen.dart # Zoomable image & native PDF viewer
    │   └── settings_screen.dart    # PIN change, auto-lock, storage, reset
    └── widgets/
        ├── document_card.dart
        └── storage_quota_card.dart
```

## Run & Build Kaise Karein

> Note: Jis PC par ye project create hua us par Flutter SDK install nahi tha, isliye pehle apne machine par Flutter install karke neeche ke steps chalayein.

### 1. Android / iOS Runner Files Generate Karein
```bash
cd ducat_wallet
flutter create . --org com.ducat.wallet --project-name ducat_wallet
```
(Ye command aapke `lib/` code ko overwrite nahi karegi — sirf Android/iOS runner files generate karegi.)

### 2. Permissions & Config Apply Karein
- `platform_config/setup_checklist.md` follow karein:
  - Android: `minSdk = 23` set karein aur `platform_config/AndroidManifest.xml` copy karein.
  - iOS: `platform_config/ios_info_plist_keys.xml` ke keys `ios/Runner/Info.plist` mein add karein aur `ios/Podfile` mein `platform :ios, '13.0'` rakhein.

### 3. Packages Install & Run Karein
```bash
flutter pub get
flutter analyze
flutter run
```

### 4. Android APK Build Karein
```bash
flutter build apk --release
```
Output APK milegi: `build/app/outputs/flutter-apk/app-release.apk`

### 5. iPhone (iOS) Build
- **Mac par:** `cd ios && pod install && cd .. && flutter build ipa` (App Store / TestFlight ke liye Apple Developer account chahiye).
- **Windows se (bina Mac ke):** Repo ko GitHub par push karein aur included `codemagic.yaml` ke saath free **Codemagic** cloud build use karein.

## Important Privacy Note
- Kyunki ye app 100% offline hai aur koi cloud server use nahi karti, **app uninstall karne par saved documents delete ho jayenge**.
- Agar student apna 6-digit PIN bhool jaye toh **Forgot PIN? Reset Wallet** se app reset karke naya PIN set kar sakta hai (purana data security ke liye delete ho jata hai).
