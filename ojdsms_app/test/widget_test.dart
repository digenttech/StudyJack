import 'package:flutter_test/flutter_test.dart';
import 'package:ojdsms_app/config/section_hold.dart';
import 'package:ojdsms_app/widgets/common_widgets.dart';

void main() {
  test('fmtDate always formats as dd/mm/yy', () {
    expect(fmtDate('2026-12-21'), '21/12/26');
    expect(fmtDate(null), '—');
  });

  test('SectionHold matches web configuration', () {
    expect(SectionHold.isHeldTitle('Users & Control'), isTrue);
    expect(SectionHold.isHeldPath('/admin/users'), isTrue);
    expect(SectionHold.isHeldPath('/students'), isFalse);
  });
}
