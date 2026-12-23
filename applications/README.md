# StudyJack — Applications (Android & Windows)

Yeh folder **Android** aur **Windows** builds ke liye hai. Dono apps **same Flutter codebase (`../ojdsms_app`)** aur **live backend (`https://studyjack.onrender.com/api/v1`)** use karte hain.

## Direct Download (`digenttech/StudyJack` Releases)

- **Android APK (Phone):**
  `https://github.com/digenttech/StudyJack/releases/latest/download/StudyJack_Android.apk`
- **Windows Installer (PC):**
  `https://github.com/digenttech/StudyJack/releases/latest/download/StudyJack_Setup_1.0.3.exe`

## Live `.env`-Connected Auto-Update (Render)

Render → Environment Variables me ye values update karein whenever a new version is released:

```env
APP_NAME=StudyJack
APP_LATEST_VERSION=1.0.3
APP_LATEST_BUILD=4
APP_MIN_SUPPORTED_VERSION=1.0.2
APP_UPDATE_MANDATORY=false
APP_UPDATE_CHECK_INTERVAL_SECONDS=300
APP_UPDATE_TITLE=StudyJack v1.0.3
APP_UPDATE_NOTES=New professional StudyJack logo|Improved adaptive icon and splash|Smooth UI and auto-update ready
APP_ANDROID_APK_URL=https://github.com/digenttech/StudyJack/releases/download/v1.0.3/StudyJack_Android_1.0.3.apk
```

App launch, resume, aur har `APP_UPDATE_CHECK_INTERVAL_SECONDS` par automatically `https://studyjack.onrender.com/api/v1/public/app-update?platform=android|windows` check karta hai.

## Cloud Build (GitHub Actions)

Tag push karne par (e.g. `v1.0.3`) `.github/workflows/build_all_platforms.yml` automatically **Android APK + Windows EXE + SHA-256 + `latest.json`** build karke GitHub Releases me publish kar deta hai.

> **Android In-Place Upgrade Note:** If users installed an APK signed with a local debug keystore, updating from a CI-built APK signed with a different debug key causes an Android signature mismatch. Use a persistent release keystore across builds (or upload the APK built with the same keystore to the GitHub Release) so updates install smoothly without uninstalling.
