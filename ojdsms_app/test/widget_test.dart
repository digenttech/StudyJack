import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ojdsms_app/config/section_hold.dart';
import 'package:ojdsms_app/theme/app_theme.dart';
import 'package:ojdsms_app/widgets/common_widgets.dart';

void main() {
  test('fmtDate always formats as dd/mm/yy', () {
    expect(fmtDate('2026-12-21'), '21/12/26');
    expect(fmtDate(null), '—');
  });

  test('SectionHold has all sections unheld and active', () {
    expect(SectionHold.isHeldTitle('Users & Control'), isFalse);
    expect(SectionHold.isHeldTitle('Attendance'), isFalse);
    expect(SectionHold.isHeldPath('/admin/users'), isFalse);
    expect(SectionHold.isHeldPath('/students'), isFalse);
  });

  testWidgets('ResponsiveSearchActionBar does not overflow on narrow phone', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: ResponsiveSearchActionBar(
              leading: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(label: const Text('All (0)'), selected: true, onSelected: (_) {}),
                    const SizedBox(width: 6),
                    ChoiceChip(label: const Text('Offline'), selected: false, onSelected: (_) {}),
                    const SizedBox(width: 6),
                    ChoiceChip(label: const Text('Online'), selected: false, onSelected: (_) {}),
                  ],
                ),
              ),
              searchHint: 'Search student...',
              onSearchChanged: (_) {},
              actions: [
                ElevatedButton.icon(
                  onPressed: () {},
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('New Admission'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('New Admission'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AppFormDialog renders header, body, and footer cleanly on phone', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: AppFormDialog(
            title: 'Create Seminar Form',
            subtitle: 'Public QR registration form',
            icon: Icons.qr_code_2_rounded,
            actions: [
              OutlinedButton(onPressed: () {}, child: const Text('Cancel')),
              ElevatedButton(onPressed: () {}, child: const Text('Save')),
            ],
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: const [
                TextField(decoration: InputDecoration(labelText: 'Title *')),
                SizedBox(height: 12),
                TextField(maxLines: 2, decoration: InputDecoration(labelText: 'Description')),
                SizedBox(height: 12),
                TextField(decoration: InputDecoration(labelText: 'Venue')),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Create Seminar Form'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('showToast uses crisp white foreground text in dark mode', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showToast(context, 'Seminar form saved'),
              child: const Text('Show'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();
    final textWidget = tester.widget<Text>(find.text('Seminar form saved'));
    expect(textWidget.style?.color, Colors.white);
  });
}
