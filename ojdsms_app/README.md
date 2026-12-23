# OJD SMS ERP — Flutter App (Android & Windows)

Single Flutter & Dart codebase targeting **Android** and **Windows**, connected by default to the **live Render backend (`https://student-management-system-mern-mnmr.onrender.com/api/v1`)** and the same MongoDB (`ojdsms_mern`) database used by the web platform.

## 1. Prerequisites
Install the [Flutter SDK](https://docs.flutter.dev/get-started/install) (`>= 3.22` / Dart `>= 3.4`):
- **Android builds**: Android SDK + JDK 17
- **Windows desktop builds**: Visual Studio Build Tools (*Desktop development with C++*)

## 2. Backend URL
Default URL is configured in `lib/config/env.dart`:
- Production (default): `https://student-management-system-mern-mnmr.onrender.com/api/v1`
- Local override (optional):
  ```bash
  flutter run --dart-define=API_BASE_URL=http://localhost:5000/api/v1
  ```

## 3. Build Commands
```bash
# Android Release APK
flutter build apk --release

# Windows Desktop Release
flutter config --enable-windows-desktop
flutter build windows --release
```

## 4. Included Modules
- Adaptive responsive shell (sidebar on Desktop/Tablet, drawer on Mobile), session picker (`X-Session`), light/dark theme toggle, RBAC, secure JWT storage.
- Auth: Staff Login, Student Login & Self-Registration, Candidate Exam Login, Forgot Password.
- Dashboard, Enquiries (Walk-in, Online, Seminar Forms), Students (4-step admission wizard with `dd/mm/yy` dates & location dropdowns), Batches (required `Courses *`), Fees & Coupons, Courses & Syllabus, Attendance, Centres/Placements/Interviews, Exams, Admin/Users/FinYears, Reports.
- Student Portal (batches-first view, `Paid` badge for `₹0` fees) & Candidate Exam Portal.
