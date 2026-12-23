import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/env.dart';

class ApiException implements Exception {
  final int statusCode;
  final String message;

  const ApiException(this.statusCode, this.message);

  @override
  String toString() => message;
}

class _CacheEntry {
  final dynamic data;
  final DateTime expiresAt;
  const _CacheEntry(this.data, this.expiresAt);
}

/// Shared singleton API client replicating client/src/api/http.js:
/// - Secure JWT storage (Keychain / Keystore / Encrypted prefs / Windows Credential Manager)
/// - `Authorization: Bearer <token>` and `X-Session: <finYear>` headers
/// - In-memory TTL cache with mutation invalidation
class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  static const _tokenKey = 'ojdsms_token';
  static const _sessionKey = 'ojdsms_session';

  final FlutterSecureStorage _secure = const FlutterSecureStorage();
  final http.Client _client = http.Client();
  final Map<String, _CacheEntry> _cache = {};

  String? _token;
  String _session = AppEnv.getCurrentFinancialYear();

  String? get token => _token;
  String get session => _session;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _session = prefs.getString(_sessionKey) ?? AppEnv.getCurrentFinancialYear();
    try {
      _token = await _secure.read(key: _tokenKey);
    } catch (_) {
      _token = prefs.getString(_tokenKey);
    }
  }

  Future<void> setToken(String? value) async {
    _token = value;
    final prefs = await SharedPreferences.getInstance();
    try {
      if (value == null || value.isEmpty) {
        await _secure.delete(key: _tokenKey);
      } else {
        await _secure.write(key: _tokenKey, value: value);
      }
    } catch (_) {
      if (value == null || value.isEmpty) {
        await prefs.remove(_tokenKey);
      } else {
        await prefs.setString(_tokenKey, value);
      }
    }
    clearCache();
  }

  Future<void> setSession(String nextSession) async {
    _session = nextSession;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionKey, nextSession);
    clearCache();
  }

  void clearCache([String? prefix]) {
    if (prefix == null || prefix.isEmpty) {
      _cache.clear();
      return;
    }
    _cache.removeWhere((k, _) => k.contains(prefix));
  }

  Uri _buildUri(String path, [Map<String, dynamic>? query]) {
    final base = AppEnv.apiBaseUrl;
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$base$normalizedPath');
    if (query == null || query.isEmpty) return uri;
    final params = <String, String>{};
    query.forEach((k, v) {
      if (v != null && v.toString().isNotEmpty) {
        params[k] = v.toString();
      }
    });
    return uri.replace(queryParameters: params.isEmpty ? null : params);
  }

  Map<String, String> _headers() => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'X-Session': _session,
        if (_token != null && _token!.isNotEmpty) 'Authorization': 'Bearer $_token',
      };

  dynamic _decode(http.Response res) {
    final body = res.body.trim();
    dynamic parsed;
    if (body.isNotEmpty) {
      try {
        parsed = jsonDecode(body);
      } catch (_) {
        parsed = {'message': body};
      }
    }
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return parsed;
    }
    final msg = parsed is Map && parsed['message'] != null
        ? parsed['message'].toString()
        : 'Request failed (${res.statusCode})';
    throw ApiException(res.statusCode, msg);
  }

  static const _requestTimeout = Duration(seconds: 60);

  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? query,
    Duration? cacheTtl,
    bool forceRefresh = false,
    Duration? timeout,
  }) async {
    final uri = _buildUri(path, query);
    final cacheKey = '$_session::$uri';
    if (!forceRefresh && cacheTtl != null) {
      final hit = _cache[cacheKey];
      if (hit != null && hit.expiresAt.isAfter(DateTime.now())) {
        return hit.data;
      }
    }
    final res = await _client
        .get(uri, headers: _headers())
        .timeout(timeout ?? _requestTimeout);
    final data = _decode(res);
    if (cacheTtl != null) {
      _cache[cacheKey] = _CacheEntry(data, DateTime.now().add(cacheTtl));
    }
    return data;
  }

  Future<dynamic> post(String path, [Map<String, dynamic>? body]) async {
    final res = await _client
        .post(_buildUri(path), headers: _headers(), body: jsonEncode(body ?? {}))
        .timeout(_requestTimeout);
    final data = _decode(res);
    clearCache();
    return data;
  }

  Future<dynamic> put(String path, [Map<String, dynamic>? body]) async {
    final res = await _client
        .put(_buildUri(path), headers: _headers(), body: jsonEncode(body ?? {}))
        .timeout(_requestTimeout);
    final data = _decode(res);
    clearCache();
    return data;
  }

  Future<dynamic> patch(String path, [Map<String, dynamic>? body]) async {
    final res = await _client
        .patch(_buildUri(path), headers: _headers(), body: jsonEncode(body ?? {}))
        .timeout(_requestTimeout);
    final data = _decode(res);
    clearCache();
    return data;
  }

  Future<dynamic> delete(String path) async {
    final res = await _client
        .delete(_buildUri(path), headers: _headers())
        .timeout(_requestTimeout);
    final data = _decode(res);
    clearCache();
    return data;
  }
}

