import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Opens a secondary module through the persistent `Más` bottom sheet.
Future<void> openSecondaryModule(WidgetTester tester, String buttonKey) async {
  await tester.tap(find.byKey(const Key('nav_tab_more')));
  await tester.pumpAndSettle();
  final tile = find.byKey(Key(buttonKey));
  await tester.ensureVisible(tile);
  await tester.tap(tile);
  await tester.pumpAndSettle();
}
