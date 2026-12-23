import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/widgets/date_picker_field.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'opens Spanish calendar on tap, blocks manual typing, and displays selected date',
    (tester) async {
      String? selectedDate;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return MaterialApp(
              locale: const Locale('es'),
              supportedLocales: const [Locale('es')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: DatePickerField(
                    key: const Key('date_field'),
                    labelText: 'Fecha límite',
                    value: selectedDate,
                    now: DateTime(2026, 12, 17),
                    onChanged: (value) => setState(() => selectedDate = value),
                  ),
                ),
              ),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('date_field')), '99/99/9999');
      await tester.pumpAndSettle();

      expect(selectedDate, isNull);
      expect(find.text('99/99/9999'), findsNothing);

      await tester.tap(find.byKey(const Key('date_field')));
      await tester.pumpAndSettle();

      final dialog = find.byType(DatePickerDialog);
      expect(dialog, findsOneWidget);
      expect(
        find.descendant(of: dialog, matching: find.byIcon(Icons.edit)),
        findsNothing,
      );
      expect(
        find.descendant(of: dialog, matching: find.byIcon(Icons.edit_outlined)),
        findsNothing,
      );
      expect(
        find.descendant(
          of: dialog,
          matching: find.textContaining(
            RegExp('diciembre', caseSensitive: false),
          ),
        ),
        findsWidgets,
      );
      expect(find.text('ACEPTAR'), findsOneWidget);
      expect(find.text('Cancelar'), findsOneWidget);

      await tester.tap(
        find.descendant(of: dialog, matching: find.text('24')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('ACEPTAR'));
      await tester.pumpAndSettle();

      expect(selectedDate, '2026-12-24');
      expect(find.text('2026-12-24'), findsOneWidget);
    },
  );

  testWidgets(
    'opens calendar on initial date and clears optional date when clear button is tapped',
    (tester) async {
      String? selectedDate = '2026-08-10';

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return MaterialApp(
              locale: const Locale('es'),
              supportedLocales: const [Locale('es')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: DatePickerField(
                    key: const Key('date_field'),
                    labelText: 'Fecha límite',
                    value: selectedDate,
                    now: DateTime(2026, 12, 17),
                    allowClear: true,
                    clearButtonKey: const Key('clear_date'),
                    onChanged: (value) => setState(() => selectedDate = value),
                  ),
                ),
              ),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('date_field')));
      await tester.pumpAndSettle();

      final dialog = find.byType(DatePickerDialog);
      expect(dialog, findsOneWidget);
      expect(
        find.descendant(
          of: dialog,
          matching: find.textContaining(
            RegExp('agosto', caseSensitive: false),
          ),
        ),
        findsWidgets,
      );

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('clear_date')));
      await tester.pumpAndSettle();

      expect(selectedDate, isNull);
      expect(find.text('2026-08-10'), findsNothing);
      expect(find.byKey(const Key('clear_date')), findsNothing);
    },
  );
}
