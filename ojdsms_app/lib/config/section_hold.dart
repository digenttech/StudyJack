/// Section hold configuration — all sections are currently active (unheld).
class SectionHold {
  static const Set<String> heldTitles = {};

  static const List<String> heldPrefixes = [];

  static bool isHeldTitle(String title) => heldTitles.contains(title);

  static bool isHeldPath(String pathname) {
    final clean = pathname.split('?').first.replaceAll(RegExp(r'/+$'), '');
    final normalized = clean.isEmpty ? '/' : clean;
    return heldPrefixes.any(
      (prefix) => normalized == prefix || normalized.startsWith('$prefix/'),
    );
  }
}
