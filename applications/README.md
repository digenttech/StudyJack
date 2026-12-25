# StudyJack — Applications (Android & Windows)

Yeh folder **Android** aur **Windows** builds ke liye hai. Dono apps **same Flutter codebase (`../ojdsms_app`)** aur **live backend (`https://studyjack.onrender.com/api/v1`)** use karte hain.

## Direct Download (`digenttech/StudyJack` Releases)

- **Android APK (Phone):**
  `https://github.com/digenttech/StudyJack/releases/latest/download/StudyJack_Android.apk`
- **Windows Installer (PC):**
  `https://github.com/digenttech/StudyJack/releases/latest/download/StudyJack_Setup_1.0.4.exe`

## Code-Driven Auto-Update (No `.env` Needed)

App updates ab **`.env` se nahi**, seedha **code** se control hote hain:

1. **Backend version & download URLs:** [`server/src/config/appUpdate.js`](../server/src/config/appUpdate.js)
   - `latestVersion`, `latestBuild`, `minSupportedVersion`, `mandatory`, `releaseNotes`, `androidApkUrl`, `windowsExeUrl`, `manifestUrl`
2. **App version & fallback manifest URL:** [`ojdsms_app/pubspec.yaml`](../ojdsms_app/pubspec.yaml) aur [`ojdsms_app/lib/config/env.dart`](../ojdsms_app/lib/config/env.dart)

App launch, resume, aur har `checkIntervalSeconds` par automatically `https://studyjack.onrender.com/api/v1/public/app-update?platform=android|windows` check karta hai (aur fallback ke roop me GitHub Releases ka `latest.json`).

**Render `.env` me koi bhi `APP_*` update variable rakhne ki zaroorat nahi hai.**

## Cloud Build (GitHub Actions)

Tag push karne par (e.g. `v1.0.3`) `.github/workflows/build_all_platforms.yml` automatically **Android APK + Windows EXE + SHA-256 + `latest.json`** build karke GitHub Releases me publish kar deta hai.

> **Android In-Place Upgrade Note:** If users installed an APK signed with a local debug keystore, updating from a CI-built APK signed with a different debug key causes an Android signature mismatch. Use a persistent release keystore across builds (or upload the APK built with the same keystore to the GitHub Release) so updates install smoothly without uninstalling.
