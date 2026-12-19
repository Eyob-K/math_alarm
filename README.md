# Math Alarm (Flutter)

## Setup
1. `flutter create .` inside this folder (generates android/ios), keep the existing lib/, assets/, pubspec.yaml.
2. `flutter pub get`
3. Follow the Android/iOS setup in the `alarm` package README (https://pub.dev/packages/alarm).
   On Android add to AndroidManifest.xml (inside <manifest>):
   ```xml
   <uses-permission android:name="android.permission.USE_FULL_SCREEN_INTENT"/>
   <uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM"/>
   <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
   <uses-permission android:name="android.permission.VIBRATE"/>
   <uses-permission android:name="android.permission.WAKE_LOCK"/>
   <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
   ```
4. `flutter run` on a real device (alarms are unreliable on emulators).

## Rules
- Easy: 1 operator. Medium: 2 operators. Hard: 3 operators including an exponent.
- 3 attempts per challenge, plus a countdown (Easy 30s / Medium 45s / Hard 60s).
- Out of attempts or out of time: annoying siren for 30s, then a NEW challenge.
- The alarm only stops when a challenge is answered correctly.
