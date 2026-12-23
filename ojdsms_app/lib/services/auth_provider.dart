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

  Future<void> bootstrap() async {
    _loading = true;
    notifyListeners();
    await _api.init();
    _session = _api.session;

    try {
      final sessRes = await _api.get(Endpoints.authSessions);
      if (sessRes is Map && sessRes['sessions'] is List) {
        final list = (sessRes['sessions'] as List).map((e) => e.toString()).toList();
        if (list.isNotEmpty) _sessions = list;
      }
    } catch (_) {
      // Keep computed current FY offline
    }

    if (_api.token == null || _api.token!.isEmpty) {
      _loading = false;
      notifyListeners();
      return;
    }

    try {
      final me = await _api.get(Endpoints.authMe);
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

  Future<void> logout() async {
    await _api.setToken(null);
    _user = null;
    notifyListeners();
  }
}

