import 'package:flutter/foundation.dart';
import '../config/endpoints.dart';
import '../config/env.dart';
import '../models/user_model.dart';
import 'api_client.dart';

class AuthProvider extends ChangeNotifier {
  final ApiClient _api = ApiClient.instance;

  UserModel? _user;
  bool _loading = true;
  String _session = AppEnv.getCurrentFinancialYear();
  List<String> _sessions = [AppEnv.getCurrentFinancialYear()];

  UserModel? get user => _user;
  bool get loading => _loading;
  bool get isAuthenticated => _user != null;
  String get session => _session;
  List<String> get sessions => _sessions;

  bool _localReady = false;

  /// Fast local-only initialization (~5ms) so `runApp()` renders frame #1 immediately.
  Future<void> initLocal() async {
    if (_localReady) return;
    _localReady = true;
    await _api.init();
    _session = _api.session;
    // If no saved token, go straight to Login without waiting for any network request!
    if (_api.token == null || _api.token!.isEmpty) {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> bootstrap() async {
    await initLocal();

    // Load sessions list in the background with a short timeout so it never stalls UI.
    final sessionsFuture = _api
        .get(Endpoints.authSessions, timeout: const Duration(seconds: 12))
        .then((sessRes) {
      if (sessRes is Map && sessRes['sessions'] is List) {
        final list = (sessRes['sessions'] as List).map((e) => e.toString()).toList();
        if (list.isNotEmpty) {
          _sessions = list;
          notifyListeners();
        }
      }
    }).catchError((_) {
      // Keep computed current FY offline
    });

    if (_api.token == null || _api.token!.isEmpty) {
      _loading = false;
      notifyListeners();
      await sessionsFuture;
      return;
    }

    try {
      final me = await _api.get(Endpoints.authMe, timeout: const Duration(seconds: 25));
      if (me is Map) {
        _user = UserModel.fromJson(Map<String, dynamic>.from(me));
      }
    } catch (_) {
      await _api.setToken(null);
      _user = null;
    } finally {
      _loading = false;
      notifyListeners();
    }
    await sessionsFuture;
  }

  Future<UserModel?> _applySession(dynamic res) async {
    if (res is! Map) return null;
    final token = res['token']?.toString();
    if (token != null && token.isNotEmpty) {
      await _api.setToken(token);
    }
    final nextSess = res['session']?.toString();
    if (nextSess != null && nextSess.isNotEmpty) {
      _session = nextSess;
      await _api.setSession(nextSess);
    }
    if (res['user'] is Map) {
      _user = UserModel.fromJson(Map<String, dynamic>.from(res['user'] as Map));
    }
    notifyListeners();
    return _user;
  }

  Future<UserModel?> login(String loginName, String password) async {
    final res = await _api.post(Endpoints.authLogin, {
      'loginName': loginName.trim(),
      'password': password,
    });
    return _applySession(res);
  }

  Future<UserModel?> register(Map<String, dynamic> payload) async {
    final res = await _api.post(Endpoints.authRegister, payload);
    return _applySession(res);
  }

  Future<UserModel?> candidateLogin(String studentCode, String password) async {
    final res = await _api.post(Endpoints.authCandidateLogin, {
      'studentCode': studentCode.trim(),
      'password': password,
    });
    return _applySession(res);
  }

  Future<String> forgotPassword(String loginName) async {
    final res = await _api.post(Endpoints.authForgot, {'loginName': loginName.trim()});
    return (res is Map ? res['message'] : null)?.toString() ?? 'Reset link requested.';
  }

  Future<void> changeSession(String nextSession) async {
    _session = nextSession;
    await _api.setSession(nextSession);
    notifyListeners();
  }

  Future<void> refreshMe() async {
    if (_api.token == null) return;
    final me = await _api.get(Endpoints.authMe, forceRefresh: true);
    if (me is Map) {
      _user = UserModel.fromJson(Map<String, dynamic>.from(me));
      notifyListeners();
    }
  }

  Future<String> updateProfile({
    required String name,
    String email = '',
    String mobile = '',
    String otherContact = '',
  }) async {
    final res = await _api.put(Endpoints.authProfile, {
      'name': name.trim(),
      'email': email.trim(),
      'mobile': mobile.trim(),
      'otherContact': otherContact.trim(),
    });
    if (res is Map && res['user'] is Map) {
      _user = UserModel.fromJson(Map<String, dynamic>.from(res['user'] as Map));
      notifyListeners();
    }
    return (res is Map ? res['message'] : null)?.toString() ?? 'Profile updated successfully.';
  }

  Future<String> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final res = await _api.post(Endpoints.authChangePassword, {
      'currentPassword': currentPassword,
      'newPassword': newPassword,
    });
    return (res is Map ? res['message'] : null)?.toString() ?? 'Password changed successfully.';
  }

  Future<void> logout() async {
    await _api.setToken(null);
    _user = null;
    notifyListeners();
  }
}

