# Windows Desktop Build & Auto-Update Guide

## Output Files (after build)
- `OJD_SMS_ERP_Setup_<version>.exe` — Distributable Inno Setup Windows Installer (per-user by default, no UAC prompt during silent updates; supports Desktop & Start Menu shortcuts and clean uninstall).
- `OJD_SMS_ERP_Setup_<version>.exe.sha256` — SHA-256 checksum for integrity verification.
- `latest.json` — Auto-update manifest consumed by installed desktop apps.

## Option 1: Automated Release via GitHub Actions (Recommended)
1. Initialize/push this project to your GitHub repository.
2. Push a version tag (e.g. `v1.0.0`) or manually run **Actions → Build & Release OJD SMS ERP (Android & Windows)** (`.github/workflows/build_all_platforms.yml`).
3. The workflow automatically:
   - Builds the Flutter Windows release with `UPDATE_MANIFEST_URL=https://github.com/<OWNER>/<REPO>/releases/latest/download/latest.json`
   - Packages `OJD_SMS_ERP_Setup_<version>.exe` via Inno Setup
   - Generates `.sha256` and `latest.json`
   - Builds the Android APK
   - Publishes all assets to **GitHub Releases**

## Option 2: Build Locally on Windows
Prerequisites:
- **Visual Studio 2022 Build Tools** (*Desktop development with C++* workload)
- **Windows Developer Mode** enabled (`start ms-settings:developers`)
- **Inno Setup 6** (`winget install JRSoftware.InnoSetup --scope user`)

Run from workspace root:
```powershell
.\scripts\build_windows_release.ps1 `
  -UpdateManifestUrl "https://github.com/<OWNER>/<REPO>/releases/latest/download/latest.json" `
  -ReleaseBaseUrl "https://github.com/<OWNER>/<REPO>/releases/download/v1.0.0" `
  -ReleaseNotes @("Initial Windows desktop release")
```

## Releasing a Mandatory Security Update
Bump `version:` in `ojdsms_app/pubspec.yaml` (e.g. `1.0.1+2`), then either:
- In GitHub Actions `workflow_dispatch`: check **`is_security_update`** and **`mandatory`**, optionally set **`min_supported_version`**.
- Or locally pass `-Mandatory -SecurityUpdate -MinSupportedVersion "1.0.1"`.

Installed apps check `latest.json` on startup and via **Profile Menu → Check for Updates**:
- **Optional update:** Non-blocking banner + dialog with Release Notes, *Update & Restart*, *Remind Later* (24h), and *Skip Version*.
- **Mandatory / Security update:** Full-screen non-dismissible gate requiring download, SHA-256 verification, install, and restart before accessing the app.

## Backend Compatibility
- Connects directly to the existing live Render API: `https://student-management-system-mern-mnmr.onrender.com/api/v1`
- No separate database or backend replacement.
