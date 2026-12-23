# StudyJack — Applications (Android & Windows)

Yeh folder **Android** aur **Windows** builds ke liye hai. Dono apps **same Flutter codebase (`../ojdsms_app`)** aur **aapke configured backend (`API_BASE_URL`)** ko use karte hain.

## Direct Download Setup

Apna APK / EXE apne **new GitHub repo** ya **khud ke server / S3 / R2** par host karein, aur `server/.env` me URL daal dein:

```env
APP_NAME=StudyJack
APP_LATEST_VERSION=1.0.2
APP_LATEST_BUILD=3
APP_UPDATE_MANDATORY=false
APP_UPDATE_CHECK_INTERVAL_SECONDS=300
APP_ANDROID_APK_URL="https://<your-host>/StudyJack_Android.apk"
APP_WINDOWS_EXE_URL="https://<your-host>/StudyJack_Setup_1.0.2.exe"
```

App launch, resume, aur har `APP_UPDATE_CHECK_INTERVAL_SECONDS` par automatically `/api/v1/public/app-update?platform=android|windows` check karta hai.

## Build Options

### Option 1: New GitHub Repo (Cloud Build via GitHub Actions)
```bash
git remote set-url origin https://github.com/<YOUR_USER>/<YOUR_NEW_REPO>.git
git add -A
git commit -m "feat: StudyJack v1.0.2"
git tag v1.0.2
git push origin main --tags
```
GitHub Actions automatically **Android APK + Windows EXE + SHA-256 + `latest.json`** build karke aapke new repo ke Releases me publish kar dega.

### Option 2: Local Build (requires Flutter SDK + Android SDK)

#### Android APK
```bash
cd ojdsms_app
flutter pub get
flutter build apk --release \
  --dart-define=API_BASE_URL=https://<your-backend>/api/v1 \
  --dart-define=APP_VERSION=1.0.2 \
  --dart-define=APP_BUILD=3
```
Output: `ojdsms_app/build/app/outputs/flutter-apk/app-release.apk`

#### Windows
```powershell
cd ojdsms_app
flutter config --enable-windows-desktop
flutter pub get
flutter build windows --release \
  --dart-define=API_BASE_URL=https://<your-backend>/api/v1 \
  --dart-define=APP_VERSION=1.0.2 \
  --dart-define=APP_BUILD=3
```
