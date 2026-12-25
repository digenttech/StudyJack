import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../services/auth_provider.dart';
import '../../services/theme_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_animations.dart';
import '../../widgets/common_widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  // 'staff' | 'student' | 'register' | 'candidate' | 'forgot'
  String _mode = 'staff';
  bool _busy = false;
  bool _obscure = true;
  String? _error;
  String? _info;

  final _loginCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _fatherCtrl = TextEditingController();
  final _addrCtrl = TextEditingController();
  String _batchMode = 'Offline';

  @override
  void dispose() {
    _loginCtrl.dispose();
    _passCtrl.dispose();
    _nameCtrl.dispose();
    _mobileCtrl.dispose();
    _emailCtrl.dispose();
    _fatherCtrl.dispose();
    _addrCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _error = null;
      _info = null;
      _busy = true;
    });
    final auth = context.read<AuthProvider>();
    try {
      if (_mode == 'forgot') {
        final msg = await auth.forgotPassword(_loginCtrl.text);
        setState(() => _info = msg);
      } else if (_mode == 'register') {
        await auth.register({
          'name': _nameCtrl.text.trim(),
          'mobile': _mobileCtrl.text.trim(),
          'email': _emailCtrl.text.trim(),
          'fatherName': _fatherCtrl.text.trim(),
          'address': _addrCtrl.text.trim(),
          'batchMode': _batchMode,
          'password': _passCtrl.text,
        });
      } else if (_mode == 'candidate') {
        await auth.candidateLogin(_loginCtrl.text, _passCtrl.text);
      } else {
        await auth.login(_loginCtrl.text, _passCtrl.text);
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _modeChip(String id, String label) {
    final active = _mode == id;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? AppColors.darkPrimary : AppColors.lightPrimary;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() {
          _mode = id;
          _error = null;
          _info = null;
        }),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 9.5),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? primary : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: primary.withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: active ? FontWeight.w800 : FontWeight.w600,
              color: active
                  ? (isDark ? const Color(0xFF061826) : Colors.white)
                  : (isDark ? AppColors.darkMuted : AppColors.lightMuted),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final isDark = theme.isDark;
    final top = isDark ? AppColors.darkSidebarTop : AppColors.lightSidebarTop;
    final bot = isDark ? AppColors.darkHeroEnd : AppColors.lightHeroEnd;

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 900;
          final brandPanel = Container(
            padding: const EdgeInsets.all(36),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [top, bot],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.3), width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.28),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Image.asset(
                    'assets/images/studyjack_logo.png',
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.high,
                  ),
                ),
                const SizedBox(height: 22),
                const Text(
                  'StudyJack',
                  style: TextStyle(fontFamily: AppTheme.displayFont, color: Colors.white, fontSize: 38, fontWeight: FontWeight.w700, letterSpacing: -1.1),
                ),
                const SizedBox(height: 8),
                Text(
                  'Next-gen Academic, Student, Batch, Fee & Exam Portal across Web, Android phones and Windows desktops.',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.84), fontSize: 14.5, height: 1.5),
                ),
                const SizedBox(height: 24),
                const Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _HeroPill('Smart Attendance & Fees'),
                    _HeroPill('Role-Based Portals'),
                    _HeroPill('Instant Auto-Updates'),
                  ],
                ),
              ],
            ),
          );

          final formPanel = Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: FadeSlideEntrance(
                  index: 1,
                  offsetY: 18,
                  child: AppCard(
                    padding: const EdgeInsets.all(24),
                    child: AnimatedSize(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _mode == 'register'
                                      ? 'Student Registration'
                                      : _mode == 'forgot'
                                          ? 'Reset Password'
                                          : _mode == 'candidate'
                                              ? 'Candidate Exam Login'
                                              : 'Sign In to StudyJack',
                                  style: const TextStyle(fontFamily: AppTheme.displayFont, fontSize: 22.5, fontWeight: FontWeight.w700, letterSpacing: -0.45),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Use your web portal credentials to continue.',
                                  style: TextStyle(fontSize: 12.5, color: isDark ? AppColors.darkMuted : AppColors.lightMuted),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: theme.toggle,
                            icon: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: isDark ? AppColors.darkRaised : AppColors.lightRaised,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            _modeChip('staff', 'Staff'),
                            _modeChip('student', 'Student'),
                            _modeChip('candidate', 'Exam'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_error != null) ...[
                        Container(
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: AppColors.dangerSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 12.5, fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (_info != null) ...[
                        Container(
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: AppColors.successSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(_info!, style: const TextStyle(color: AppColors.success, fontSize: 12.5, fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (_mode == 'register') ...[
                        TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'Full Name *')),
                        const SizedBox(height: 10),
                        TextField(controller: _mobileCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile Number *')),
                        const SizedBox(height: 10),
                        TextField(controller: _emailCtrl, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email')),
                        const SizedBox(height: 10),
                        TextField(controller: _fatherCtrl, decoration: const InputDecoration(labelText: 'Father Name')),
                        const SizedBox(height: 10),
                        TextField(controller: _addrCtrl, decoration: const InputDecoration(labelText: 'Address')),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          initialValue: _batchMode,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Preferred Mode'),
                          items: const [
                            DropdownMenuItem(value: 'Offline', child: Text('Offline Batch')),
                            DropdownMenuItem(value: 'Online', child: Text('Online Batch')),
                          ],
                          onChanged: (v) => setState(() => _batchMode = v ?? 'Offline'),
                        ),
                        const SizedBox(height: 10),
                      ] else ...[
                        TextField(
                          controller: _loginCtrl,
                          decoration: InputDecoration(
                            labelText: _mode == 'candidate'
                                ? 'Student Code'
                                : _mode == 'student'
                                    ? 'Student ID / Mobile'
                                    : 'Login Name',
                            prefixIcon: const Icon(Icons.person_outline_rounded, size: 19),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (_mode != 'forgot') ...[
                        TextField(
                          controller: _passCtrl,
                          obscureText: _obscure,
                          onSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                            labelText: 'Password',
                            prefixIcon: const Icon(Icons.lock_outline_rounded, size: 19),
                            suffixIcon: IconButton(
                              icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 19),
                              onPressed: () => setState(() => _obscure = !_obscure),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      SizedBox(
                        height: 44,
                        child: ElevatedButton(
                          onPressed: _busy ? null : _submit,
                          child: _busy
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                              : Text(
                                  _mode == 'register'
                                      ? 'Create Student Account'
                                      : _mode == 'forgot'
                                          ? 'Send Reset Request'
                                          : 'Sign In',
                                ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          if (_mode == 'student')
                            TextButton(
                              onPressed: () => setState(() => _mode = 'register'),
                              child: const Text('New student? Register'),
                            )
                          else if (_mode == 'register')
                            TextButton(
                              onPressed: () => setState(() => _mode = 'student'),
                              child: const Text('Already registered? Login'),
                            )
                          else
                            const SizedBox.shrink(),
                          TextButton(
                            onPressed: () => setState(() => _mode = _mode == 'forgot' ? 'staff' : 'forgot'),
                            child: Text(_mode == 'forgot' ? 'Back to Login' : 'Forgot password?'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              ),
            ),
            ),
          );

          if (isWide) {
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
              child: Row(
                children: [
                  Expanded(flex: 5, child: brandPanel),
                  Expanded(flex: 6, child: formPanel),
                ],
              ),
            );
          }
          final topInset = MediaQuery.paddingOf(context).top;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.fromLTRB(20, topInset > 0 ? topInset + 14 : 20, 14, 18),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [top, bot]),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.14),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.3), width: 1.2),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.2),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Image.asset(
                          'assets/images/studyjack_logo.png',
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.high,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('StudyJack', style: TextStyle(fontFamily: AppTheme.displayFont, color: Colors.white, fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -0.45)),
                            Text('Smart Learning & ERP', style: TextStyle(color: Colors.white.withOpacity(0.8), fontSize: 11.5)),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Toggle theme',
                        onPressed: theme.toggle,
                        icon: Icon(
                          isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(child: SafeArea(top: false, child: formPanel)),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _HeroPill extends StatelessWidget {
  final String text;
  const _HeroPill(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withOpacity(0.24)),
      ),
      child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

