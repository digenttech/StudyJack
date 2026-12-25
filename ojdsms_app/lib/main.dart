import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'config/section_hold.dart';
import 'screens/admin/admin_screen.dart';
import 'screens/attendance/attendance_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/batches/batches_screen.dart';
import 'screens/centres/centres_screen.dart';
import 'screens/courses/courses_screen.dart';
import 'screens/dashboard/dashboard_screen.dart';
import 'screens/enquiries/enquiries_screen.dart';
import 'screens/enquiries/seminar_forms_screen.dart';
import 'screens/exams/exams_screen.dart';
import 'screens/fees/fees_screen.dart';
import 'screens/held/held_section_screen.dart';
import 'screens/reports/reports_screen.dart';
import 'screens/student_portal/candidate_exam_screen.dart';
import 'screens/student_portal/student_dashboard_screen.dart';
import 'screens/students/students_screen.dart';
import 'services/auth_provider.dart';
import 'services/theme_provider.dart';
import 'services/update_provider.dart';
import 'theme/app_theme.dart';
import 'widgets/app_shell.dart';
import 'widgets/common_widgets.dart';
import 'widgets/update_dialog.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
    ),
  );
  final auth = AuthProvider();
  final theme = ThemeProvider();
  final updater = UpdateProvider();
  // Read only local storage before runApp() so frame #1 renders immediately on mobile.
  await Future.wait([auth.initLocal(), theme.load()]);
  // Run auth verification and auto-update check in parallel in the background.
  auth.bootstrap();
  updater.checkOnStartup();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: theme),
        ChangeNotifierProvider.value(value: updater),
      ],
      child: const StudyJackApp(),
    ),
  );
}

class _SmoothScrollBehavior extends MaterialScrollBehavior {
  const _SmoothScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
}

class StudyJackApp extends StatelessWidget {
  const StudyJackApp({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    return MaterialApp(
      title: 'StudyJack',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const _SmoothScrollBehavior(),
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: theme.mode,
      home: const _RootGate(),
    );
  }
}

class _RootGate extends StatefulWidget {
  const _RootGate();

  @override
  State<_RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<_RootGate> with WidgetsBindingObserver {
  bool _promptScheduled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<UpdateProvider>().checkOnResume();
    }
  }

  void _maybeShowAutoUpdatePrompt(UpdateProvider updater) {
    if (!updater.autoPromptPending ||
        updater.isMandatoryUpdateRequired ||
        updater.manifest == null ||
        _promptScheduled) {
      return;
    }
    _promptScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _promptScheduled = false;
      if (!mounted || !updater.autoPromptPending) return;
      await showUpdateDialog(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final updater = context.watch<UpdateProvider>();
    if (updater.isMandatoryUpdateRequired) {
      return const MandatoryUpdateGate();
    }
    final auth = context.watch<AuthProvider>();
    if (auth.loading) {
      return const Scaffold(body: AppLoading(label: 'Opening StudyJack...'));
    }
    _maybeShowAutoUpdatePrompt(updater);
    if (!auth.isAuthenticated) return const LoginScreen();
    final user = auth.user!;
    if (user.isCandidate) return const CandidateExamScreen();
    if (user.isStudent) return const _StudentWorkspace();
    return const _StaffWorkspace();
  }
}

class _StaffWorkspace extends StatefulWidget {
  const _StaffWorkspace();

  @override
  State<_StaffWorkspace> createState() => _StaffWorkspaceState();
}

class _StaffWorkspaceState extends State<_StaffWorkspace> {
  String _activeId = 'dashboard';
  Map<String, dynamic>? _pendingEnquiryForAdmission;

  static const _staffNav = [
    NavItem(id: 'dashboard', label: 'Dashboard', icon: Icons.dashboard_outlined, permKey: 'dashboard'),
    NavItem(id: 'enquiries', label: 'Enquiry', icon: Icons.person_search_outlined, permKey: 'enquiries'),
    NavItem(id: 'seminars', label: 'Seminar Forms', icon: Icons.qr_code_2_rounded, permKey: 'seminar-forms'),
    NavItem(id: 'students', label: 'Students', icon: Icons.school_outlined, permKey: 'students'),
    NavItem(id: 'batches', label: 'My Batches', icon: Icons.calendar_today_outlined, permKey: 'batches'),
    NavItem(id: 'timetable', label: 'My Time Table', icon: Icons.grid_view_rounded, permKey: 'batches'),
    NavItem(id: 'batch-setup', label: 'Days, Rooms & Slots', icon: Icons.meeting_room_outlined, permKey: 'batch-days'),
    NavItem(id: 'fees', label: 'Fees & Pending', icon: Icons.receipt_long_outlined, permKey: 'pay-fee'),
    NavItem(id: 'coupons', label: 'Coupon Codes', icon: Icons.local_offer_outlined, permKey: 'pay-fee'),
    NavItem(id: 'courses', label: 'Courses', icon: Icons.menu_book_outlined, permKey: 'courses'),
    NavItem(id: 'attendance', label: 'Attendance', icon: Icons.fact_check_outlined, permKey: 'attendance'),
    NavItem(id: 'centres', label: 'Centres & Placements', icon: Icons.business_outlined, permKey: 'centres'),
    NavItem(id: 'exams', label: 'Exams & Questions', icon: Icons.workspace_premium_outlined, permKey: 'exams'),
    NavItem(id: 'admin', label: 'Users & Control', icon: Icons.admin_panel_settings_outlined, permKey: 'users'),
    NavItem(id: 'reports', label: 'Reports', icon: Icons.bar_chart_outlined, permKey: 'reports'),
  ];

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final visibleItems = _staffNav.where((item) => item.permKey == null || (user?.canAccess(item.permKey!) ?? false)).toList();
    if (visibleItems.isEmpty) {
      return AppShell(
        title: 'Dashboard',
        activeId: 'dashboard',
        items: [_staffNav.first],
        onSelect: (_) {},
        child: const Center(
          child: EmptyState(
            icon: Icons.lock_outline_rounded,
            title: 'No sections assigned',
            subtitle: 'Please contact your administrator to enable menu access for your role.',
          ),
        ),
      );
    }
    final activeItem = visibleItems.firstWhere((e) => e.id == _activeId, orElse: () => visibleItems.first);

    Widget body;
    if (activeItem.isHeld || SectionHold.isHeldTitle(activeItem.label)) {
      body = HeldSectionScreen(
        title: activeItem.label,
        onGoDashboard: () => setState(() => _activeId = 'dashboard'),
        onGoLeads: () => setState(() => _activeId = 'enquiries'),
      );
    } else {
      switch (activeItem.id) {
      case 'dashboard':
        body = DashboardScreen(onNavigate: (id) => setState(() => _activeId = id));
        break;
      case 'enquiries':
        body = EnquiriesScreen(
          onRegisterStudent: (enq) => setState(() {
            _pendingEnquiryForAdmission = enq;
            _activeId = 'students';
          }),
        );
        break;
      case 'seminars':
        body = const SeminarFormsScreen();
        break;
      case 'students':
        body = StudentsScreen(
          initialEnquiry: _pendingEnquiryForAdmission,
          onEnquiryConsumed: () => _pendingEnquiryForAdmission = null,
        );
        break;
      case 'batches':
        body = const BatchesScreen(key: ValueKey('batches-list'), initialTab: 0);
        break;
      case 'timetable':
        body = const BatchesScreen(key: ValueKey('batches-tt'), initialTab: 1);
        break;
      case 'batch-setup':
        body = const BatchesScreen(key: ValueKey('batches-setup'), initialTab: 2);
        break;
      case 'attendance':
        body = const AttendanceScreen();
        break;
      case 'fees':
        body = const FeesScreen(key: ValueKey('fees-main'), initialTab: 0);
        break;
      case 'coupons':
        body = const FeesScreen(key: ValueKey('fees-coupons'), initialTab: 3);
        break;
      case 'courses':
        body = const CoursesScreen();
        break;
      case 'centres':
        body = const CentresScreen();
        break;
      case 'exams':
        body = const ExamsScreen();
        break;
      case 'admin':
        body = const AdminScreen();
        break;
      case 'reports':
        body = const ReportsScreen();
        break;
      default:
        body = DashboardScreen(onNavigate: (id) => setState(() => _activeId = id));
        break;
      }
    }

    return AppShell(
      title: activeItem.label,
      activeId: activeItem.id,
      items: visibleItems,
      onSelect: (id) => setState(() => _activeId = id),
      child: body,
    );
  }
}

class _StudentWorkspace extends StatefulWidget {
  const _StudentWorkspace();

  @override
  State<_StudentWorkspace> createState() => _StudentWorkspaceState();
}

class _StudentWorkspaceState extends State<_StudentWorkspace> {
  String _tab = 'overview';

  static const _studentNav = [
    NavItem(id: 'overview', label: 'Student Dashboard', icon: Icons.dashboard_outlined),
    NavItem(id: 'academics', label: 'Courses & Batches', icon: Icons.menu_book_outlined),
    NavItem(id: 'fees', label: 'Fees & Attempts', icon: Icons.receipt_long_outlined),
    NavItem(id: 'attendance', label: 'Attendance', icon: Icons.fact_check_outlined),
    NavItem(id: 'exams', label: 'Exams & Results', icon: Icons.workspace_premium_outlined),
    NavItem(id: 'profile', label: 'My Profile', icon: Icons.person_outline_rounded),
  ];

  static const _leadNav = [
    NavItem(id: 'profile', label: 'My Profile', icon: Icons.person_outline_rounded),
    NavItem(id: 'academics', label: 'Courses', icon: Icons.menu_book_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final items = (user?.isLeadAccount ?? false) ? _leadNav : _studentNav;
    final active = items.firstWhere((e) => e.id == _tab, orElse: () => items.first);
    return AppShell(
      title: active.label,
      activeId: active.id,
      items: items,
      isStudentPortal: true,
      onSelect: (id) => setState(() => _tab = id),
      child: StudentDashboardScreen(
        activeTab: active.id,
        onTabChanged: (t) => setState(() => _tab = t),
      ),
    );
  }
}
