# Setup: build and run Life Manager

The app lives in `lib/` and `test/`. Flutter generates or refreshes platform scaffolding in step 2; platform-specific configuration is described below.

> This code was written without a working Flutter SDK on the authoring machine, so it has **not been compiled yet**.
> Run `flutter analyze` and `flutter test` first (step 3) and fix anything they report before building.

---

## 1. Install the tools

| Tool | Needed for | Notes |
|---|---|---|
| **Git** | Flutter itself | `winget install Git.Git` |
| **Flutter (latest stable)** | Everything | Extract to e.g. `C:\dev\flutter` and add `C:\dev\flutter\bin` to PATH. |
| **Android Studio** | Android builds | Install the Android SDK, an emulator, and accept licenses: `flutter doctor --android-licenses` |
| **Mac with Xcode** | iPhone builds | iOS apps can only be built on macOS (or a cloud Mac service such as Codemagic). An Apple Developer account is needed to install on devices / publish. |
| **Visual Studio 2022** | Windows desktop builds | Install the **Desktop development with C++** workload, including CMake and the Windows 10/11 SDK. |

Check with:

```powershell
flutter doctor
```

## 2. Generate the platform folders

From this folder (`life_manager/`):

```powershell
flutter create . --org com.lifemanager --project-name life_manager --platforms android,ios,windows
flutter pub get
```

`flutter create .` only adds missing files; it keeps `lib/`, `test/` and `pubspec.yaml`.

## 3. Verify the code

```powershell
flutter analyze
flutter test
```

If `pub get` reports a version conflict, run `flutter pub upgrade --major-versions` and re-run the tests (APIs used are listed in section 7).

## 4. Android configuration

**`android/app/build.gradle.kts`** (or `build.gradle`): set the minimum SDK and enable desugaring (needed by `flutter_local_notifications`):

```kotlin
android {
    defaultConfig {
        minSdk = 26            // Health Connect requires 26+
    }
    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
```

**`android/app/src/main/kotlin/.../MainActivity.kt`**: `local_auth` needs a `FlutterFragmentActivity`:

```kotlin
package com.lifemanager.life_manager

import io.flutter.embedding.android.FlutterFragmentActivity

class MainActivity : FlutterFragmentActivity()
```

**`android/app/src/main/AndroidManifest.xml`**: add inside `<manifest>` (above `<application>`):

```xml
<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
<uses-permission android:name="android.permission.USE_BIOMETRIC"/>
<uses-permission android:name="android.permission.health.READ_STEPS"/>
<uses-permission android:name="android.permission.health.READ_SLEEP"/>

<queries>
    <package android:name="com.google.android.apps.healthdata"/>
</queries>
```

and inside `<application>`:

```xml
<receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver"/>
<receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
    <intent-filter>
        <action android:name="android.intent.action.BOOT_COMPLETED"/>
        <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
        <action android:name="android.intent.action.QUICKBOOT_POWERON"/>
        <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
    </intent-filter>
</receiver>

<!-- Health Connect permission rationale -->
<activity-alias
    android:name="ViewPermissionUsageActivity"
    android:exported="true"
    android:targetActivity=".MainActivity"
    android:permission="android.permission.START_VIEW_PERMISSION_USAGE">
    <intent-filter>
        <action android:name="android.intent.action.VIEW_PERMISSION_USAGE"/>
        <category android:name="android.intent.category.HEALTH_PERMISSIONS"/>
    </intent-filter>
</activity-alias>
```

and inside the main `<activity>`:

```xml
<intent-filter>
    <action android:name="androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE"/>
</intent-filter>
```

## 5. iOS configuration (on a Mac)

**`ios/Podfile`**: `platform :ios, '14.0'`

**`ios/Runner/Info.plist`**: add:

```xml
<key>NSFaceIDUsageDescription</key>
<string>Unlock Life Manager with Face ID.</string>
<key>NSHealthShareUsageDescription</key>
<string>Import your steps and sleep into your Physical Health activities.</string>
<key>NSHealthUpdateUsageDescription</key>
<string>Life Manager does not write health data.</string>
```

**Xcode → Runner → Signing & Capabilities**: add **HealthKit**.

**`ios/Runner/AppDelegate.swift`**: inside `application(_:didFinishLaunchingWithOptions:)`, before `GeneratedPluginRegistrant.register(with: self)`:

```swift
if #available(iOS 10.0, *) {
  UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
}
```

Then `cd ios && pod install`.

## 6. Run and build

```powershell
flutter run                      # on a connected phone or emulator
flutter run -d windows           # Windows desktop (requires Visual Studio C++ tools)
flutter build windows            # Windows desktop release build
flutter build apk --release      # Android APK
flutter build appbundle          # Android (Play Store)
flutter build ipa                # iOS (on a Mac)
```

Windows uses SQLite through `sqflite_common_ffi`; unlike the mobile SQLCipher database, its local database and exported `.lmdb` files are not encrypted at rest. The Windows backup flow saves/opens the SQLite file directly. Local notifications and Health Connect/HealthKit imports remain phone-only. PDF export opens the Windows print/save dialog.

If Flutter reports that building with plugins requires symlink support, enable **Developer Mode** in Windows Settings → System → For developers, then run `flutter pub get` again.

## 7. Package APIs used (for troubleshooting upgrades)

| Package | Version range | API used |
|---|---|---|
| flutter_riverpod | ^2.6 | `StateProvider`, `FutureProvider.family`, `AsyncValue.when(skipLoadingOnReload:)` |
| sqflite_sqlcipher | ^3.1 | `openDatabase(path, password:, version:, onConfigure:, onCreate:)`, `ATTACH … KEY`, `sqlcipher_export`, `PRAGMA rekey` |
| flutter_local_notifications | ^17.2 | `zonedSchedule(..., androidScheduleMode:, uiLocalNotificationDateInterpretation:, matchDateTimeComponents:)` (v19 removed `uiLocalNotificationDateInterpretation`) |
| flutter_timezone | ^3.0 | `getLocalTimezone()` returns `String` (v4 returns an object) |
| local_auth | ^2.3 | `authenticate(localizedReason:, options: AuthenticationOptions(...))` |
| flutter_secure_storage | ^9.2 | `AndroidOptions(encryptedSharedPreferences: true)` |
| share_plus | ^10.1 | `Share.shareXFiles` (v11 moved to `SharePlus.instance.share`) |
| file_picker | ^8.1 | `FilePicker.platform.pickFiles` |
| printing / pdf | ^5.13 / ^3.11 | `Printing.sharePdf`, `pw.MultiPage` |
| health | ^11.0 | `Health().configure()`, `requestAuthorization`, `getTotalStepsInInterval`, `getHealthDataFromTypes(types:, startTime:, endTime:)` |
