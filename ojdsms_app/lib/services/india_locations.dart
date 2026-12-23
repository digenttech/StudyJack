import 'dart:convert';
import 'package:http/http.dart' as http;

/// Mirror of client/src/utils/indiaLocations.js:
/// - States (countriesnow API + full fallback list)
/// - Exact State -> Districts (official Indian-States-And-Districts JSON)
/// - Cities per State
/// - 6-digit PIN auto-fill via India Post API
class PincodeInfo {
  final String state;
  final String district;
  final List<String> cities;
  const PincodeInfo({required this.state, required this.district, required this.cities});
}

class IndiaLocations {
  static const List<String> fallbackStates = [
    'Andhra Pradesh', 'Arunachal Pradesh', 'Assam', 'Bihar', 'Chhattisgarh',
    'Delhi', 'Goa', 'Gujarat', 'Haryana', 'Himachal Pradesh', 'Jharkhand',
    'Karnataka', 'Kerala', 'Madhya Pradesh', 'Maharashtra', 'Manipur',
    'Meghalaya', 'Mizoram', 'Nagaland', 'Odisha', 'Punjab', 'Rajasthan',
    'Sikkim', 'Tamil Nadu', 'Telangana', 'Tripura', 'Uttar Pradesh',
    'Uttarakhand', 'West Bengal', 'Andaman and Nicobar Islands', 'Chandigarh',
    'Dadra and Nagar Haveli and Daman and Diu', 'Jammu and Kashmir', 'Ladakh',
    'Lakshadweep', 'Puducherry',
  ];

  static List<String>? _cachedStates;
  static Map<String, List<String>>? _cachedDistricts;
  static final Map<String, List<String>> _cachedCities = {};

  static Future<List<String>> fetchStates() async {
    if (_cachedStates != null && _cachedStates!.isNotEmpty) return _cachedStates!;
    try {
      final res = await http
          .post(
            Uri.parse('https://countriesnow.space/api/v0.1/countries/states'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'country': 'India'}),
          )
          .timeout(const Duration(seconds: 8));
      final json = jsonDecode(res.body);
      final list = ((json?['data']?['states'] as List?) ?? [])
          .map((s) => (s?['name'] ?? '').toString().trim())
          .where((e) => e.isNotEmpty)
          .toList()
        ..sort();
      if (list.isNotEmpty) {
        _cachedStates = list;
        return list;
      }
    } catch (_) {}
    return fallbackStates;
  }

  static Future<List<String>> fetchDistricts(String stateName) async {
    final key = stateName.trim().toLowerCase();
    if (key.isEmpty) return [];
    if (_cachedDistricts == null) {
      try {
        final res = await http
            .get(Uri.parse(
              'https://raw.githubusercontent.com/sab99r/Indian-States-And-Districts/master/states-and-districts.json',
            ))
            .timeout(const Duration(seconds: 8));
        final json = jsonDecode(res.body);
        final map = <String, List<String>>{};
        for (final item in ((json?['states'] as List?) ?? [])) {
          final sName = (item?['state'] ?? '').toString().trim().toLowerCase();
          final dists = ((item?['districts'] as List?) ?? [])
              .map((d) => d.toString().trim())
              .where((e) => e.isNotEmpty)
              .toSet()
              .toList()
            ..sort();
          if (sName.isNotEmpty && dists.isNotEmpty) map[sName] = dists;
        }
        if (map.isNotEmpty) _cachedDistricts = map;
      } catch (_) {}
    }
    if (_cachedDistricts != null) {
      if (_cachedDistricts!.containsKey(key)) return _cachedDistricts![key]!;
      for (final entry in _cachedDistricts!.entries) {
        if (entry.key.contains(key) || key.contains(entry.key)) return entry.value;
      }
    }
    return fetchCities(stateName);
  }

  static Future<List<String>> fetchCities(String stateName) async {
    final key = stateName.trim();
    if (key.isEmpty) return [];
    if (_cachedCities.containsKey(key)) return _cachedCities[key]!;
    try {
      final res = await http
          .post(
            Uri.parse('https://countriesnow.space/api/v0.1/countries/state/cities'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'country': 'India', 'state': key}),
          )
          .timeout(const Duration(seconds: 8));
      final json = jsonDecode(res.body);
      final list = ((json?['data'] as List?) ?? [])
          .map((c) => c.toString().trim())
          .where((e) => e.isNotEmpty)
          .toSet()
          .toList()
        ..sort();
      if (list.isNotEmpty) {
        _cachedCities[key] = list;
        return list;
      }
    } catch (_) {}
    return [];
  }

  static Future<PincodeInfo?> lookupPincode(String pin) async {
    final clean = pin.replaceAll(RegExp(r'\D'), '');
    if (clean.length != 6) return null;
    try {
      final res = await http
          .get(Uri.parse('https://api.postalpincode.in/pincode/$clean'))
          .timeout(const Duration(seconds: 8));
      final json = jsonDecode(res.body);
      final entry = json is List && json.isNotEmpty ? json[0] : null;
      if (entry?['Status'] != 'Success') return null;
      final offices = (entry?['PostOffice'] as List?) ?? [];
      if (offices.isEmpty) return null;
      final state = (offices[0]['State'] ?? '').toString();
      final district = (offices[0]['District'] ?? '').toString();
      final cities = <String>{
        if (district.isNotEmpty) district,
        ...offices.map((o) => (o['Block'] ?? o['Division'] ?? o['Name'] ?? '').toString().trim()),
      }.where((e) => e.isNotEmpty).toList()
        ..sort();
      return PincodeInfo(state: state, district: district, cities: cities);
    } catch (_) {
      return null;
    }
  }
}

