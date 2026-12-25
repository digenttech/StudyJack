/**
 * StudyJack App Branding & Auto-Update Configuration (Code-Driven)
 *
 * Edit this file directly whenever you release a new Android or Windows version.
 * No `.env` / Render environment variables are read for app updates.
 */
export const appUpdateConfig = {
  appName: 'StudyJack',
  latestVersion: '1.0.4',
  latestBuild: 5,
  minSupportedVersion: '1.0.2',
  mandatory: false,
  isSecurityUpdate: false,
  checkIntervalSeconds: 300,
  title: 'StudyJack v1.0.4',
  releaseDate: '2026-12-25',
  releaseNotes: [
    'New purple StudyJack logo & branded loader across all platforms',
    'Space Grotesk + Manrope typography pairing',
    'My Time Table, Days/Rooms/Slots & Coupon Codes',
    'All sections active + dark-mode & mobile layout fixes',
  ],

  // Android APK release asset
  androidApkUrl:
    'https://github.com/digenttech/StudyJack/releases/download/v1.0.4/StudyJack_Android_1.0.4.apk',
  androidApkSha256: '',
  androidApkSize: 0,

  // Windows installer release asset
  windowsExeUrl:
    'https://github.com/digenttech/StudyJack/releases/download/v1.0.4/StudyJack_Setup_1.0.4.exe',
  windowsExeSha256: '',
  windowsExeSize: 0,

  // Fallback latest.json manifest hosted on GitHub Releases
  manifestUrl:
    'https://github.com/digenttech/StudyJack/releases/latest/download/latest.json',
};

