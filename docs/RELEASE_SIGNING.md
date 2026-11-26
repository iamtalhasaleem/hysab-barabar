# Release signing and publishing

Release builds are signed with **your own upload key**. Android only lets an app update over an installed copy if both are signed with the same key, so:

> **A phone that has a debug-signed copy must uninstall it first, and uninstalling erases the app's data. Make a backup first (Settings, Backup or Backup and share), then restore it after installing the release build.**

## One-time setup

1. Create a keystore (keep it somewhere safe, **outside** this repository):

   ```
   keytool -genkeypair -v -keystore hysab-upload.jks -storetype PKCS12 -keyalg RSA -keysize 2048 -validity 10000 -alias hysab
   ```

2. Create `android/key.properties` (ignored by git):

   ```
   storePassword=<your store password>
   keyPassword=<your key password>
   keyAlias=hysab
   storeFile=<absolute path to hysab-upload.jks, with forward slashes>
   ```

3. **Back up the `.jks` file and both passwords** (a password manager or an offline drive). If you lose them you cannot publish updates to the same Google Play listing.

Never commit `key.properties` or any `.jks` file. Both are in `android/.gitignore`.

## Build

```
flutter build appbundle --release            # upload this to Google Play
flutter build apk --release --split-per-abi  # APKs per architecture
flutter build apk --release                  # one universal APK
```

Outputs are under `build/app/outputs/`. Without `android/key.properties` the build falls back to the debug key, which is fine for local testing but not for the store.

## Verify a build is signed with your key

```
apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk
```

## Versioning

Edit `version:` in `pubspec.yaml`, for example `1.0.1+2`. The part before `+` is the version name users see; the number after `+` is the build number and must go up for every Play Store upload.

## Play Console checklist

- **Privacy policy:** host `docs/PRIVACY_POLICY.md` as a web page (GitHub Pages works) and paste the link. Put your contact email in it first.
- **App content:** no ads, no account, no data collected or shared (see the policy).
- **Store listing text and screenshots:** `docs/PLAY_STORE_LISTING.md`.
- **Play App Signing:** turn it on; the keystore above becomes the upload key.
- **Permissions to declare:** notifications (reminders and alerts), biometrics (fingerprint lock). Photos are picked with the system picker.
- **Data safety form:** collects no data; no data is shared; data stays on the device.
