/// Exact mirror of client/src/config/sectionHold.js.
class SectionHold {
  static const Set<String> heldTitles = {
    'Attendance',
    'Centres & Placements',
    'Exams',
    'Users & Control',
    'Reports',
  };

  static const List<String> heldPrefixes = [
    '/attendance',
    '/centres',
    '/form-allocations',
    '/exams',
    '/admin',
    '/reports',
  ];

  static bool isHeldTitle(String title) => heldTitles.contains(title);

  static bool isHeldPath(String pathname) {
    final clean = pathname.split('?').first.replaceAll(RegExp(r'/+$'), '');
    final normalized = clean.isEmpty ? '/' : clean;
    return heldPrefixes.any(
      (prefix) => normalized == prefix || normalized.startsWith('$prefix/'),
    );
  }
}

