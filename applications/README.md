# OJD SMS ERP — Applications (Android & Windows)

Yeh folder sirf **Android** aur **Windows** applications ke liye rakha gaya hai. Dono apps **same Flutter codebase (`../ojdsms_app`)** aur **same live Render backend (`https://student-management-system-mern-mnmr.onrender.com/api/v1`)** use karte hain.

## Folder Structure

- **`android/OJD_SMS_ERP_Android.apk`** — Ready Release APK (`51.65 MB`). Kisi bhi Android phone par install karke Wi-Fi ya Mobile Data se chala sakte hain.
- **`windows/README.md`** — Windows `.exe` build instructions (local ya GitHub Actions cloud build).
- **`build_all_platforms.yml`** — GitHub Actions workflow jo cloud par **Android APK + Windows EXE** build kar deta hai.

## Platform Runner Status (`../ojdsms_app`)

- `android/` — Ready & Built
- `windows/` — Ready (build requires Visual Studio Desktop C++ workload or GitHub Actions)

## One-Command Builds

### Android
```bash
cd ojdsms_app
flutter build apk --release --dart-define=API_BASE_URL=https://student-management-system-mern-mnmr.onrender.com/api/v1
```
Output: `ojdsms_app/build/app/outputs/flutter-apk/app-release.apk`

### Windows
```powershell
cd ojdsms_app
flutter config --enable-windows-desktop
flutter pub get
flutter build windows --release --dart-define=API_BASE_URL=https://student-management-system-mern-mnmr.onrender.com/api/v1
```
Output: `ojdsms_app/build/windows/x64/runner/Release/`


