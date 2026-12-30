# The Android app
## Install the APK
1. Send `shree-seva-samiti-demo.apk` to the phone (WhatsApp to yourself, email, Google Drive or cable) and tap it.
2. Android asks to allow installing from this source. Allow it for that app, go back and tap **Install**. Play Protect may warn because the app is not from the Play Store: choose **Install anyway**.
3. Needs Android 7 or newer.

A newer APK installs over the old one only when both are signed with the same key. Otherwise uninstall the old one first.

## Build it yourself
Install Flutter 3.50.4 and Android Studio (it brings the Android tools), run `flutter doctor`, then `npm run apk`. The file appears in `release`.
Add the address of an online server to build it in: `npm run apk -- https://your-server`.

## Settings
Package id `in.shreesevasamiti.app` (change with the Gradle property `applicationId`). Demo builds may use plain `http` on the home network; production builds may not. The demo is signed with a test key. The Play Store needs your own key, kept outside GitHub.
