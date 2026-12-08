import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matching/screens/column_mapping_screen.dart';
import 'package:matching/services/file_import_service.dart';

const _prepared = PreparedStatement(
  fileName: 'synthetic.csv',
  fingerprint: 'synthetic',
  headers: ['Date', 'المبلغ Amount', 'الرصيد Running balance'],
  rows: [
    ['2026-12-01', '25', '1025'],
    ['2026-12-02', '10', '1035'],
  ],
  headerRowNumber: 1,
  suggestedMapping: null,
);

Future<void> _open(
  WidgetTester tester, {
  required ColumnMapping? mapping,
  required ValueChanged<ColumnMapping?> onResult,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 640);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: const TextScaler.linear(1.8)),
      child: child!,
    ),
    home: Scaffold(body: Builder(builder: (context) {
      return TextButton(
        onPressed: () async {
          onResult(
              await Navigator.of(context).push(MaterialPageRoute<ColumnMapping>(
            fullscreenDialog: true,
            builder: (_) => Directionality(
              textDirection: TextDirection.rtl,
              child: ColumnMappingScreen(
                prepared: _prepared,
                initial: mapping,
                statementLabel: 'كشف البنك',
              ),
            ),
          )));
        },
        child: const Text('open'),
      );
    })),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('explains missing required column before allowing approval',
      (tester) async {
    await _open(tester,
        mapping: null, onResult: (_) => fail('unexpected result'));
    final action = find.widgetWithText(FilledButton, 'اعتماد أعمدة الكشف');
    expect(tester.widget<FilledButton>(action).onPressed, isNull);
    expect(find.text('اختر عمود التاريخ وعمودًا للمبلغ أو المدين أو الدائن.'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'blocks using running balance as movement until corrected, then returns the original roles',
      (tester) async {
    ColumnMapping? approved;
    await _open(
      tester,
      mapping: const ColumnMapping(date: 0, amount: 2, balance: 2),
      onResult: (mapping) => approved = mapping,
    );
    final action = find.widgetWithText(FilledButton, 'اعتماد أعمدة الكشف');
    expect(tester.widget<FilledButton>(action).onPressed, isNull);
    expect(find.textContaining('اختر عمودًا مختلفًا'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('المبلغ المباشر'), 180,
        scrollable: find.byType(Scrollable).first);
    final dropdown = find.descendant(
      of: find
          .ancestor(
              of: find.text('المبلغ المباشر'), matching: find.byType(Card))
          .first,
      matching: find.byType(DropdownButton<int?>),
    );
    await tester.ensureVisible(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('2 — المبلغ Amount').last);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(action).onPressed, isNotNull);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(approved?.date, 0);
    expect(approved?.balance, 2);
    expect(approved?.amount, 1);
    final imported = FileImportService().buildStatement(_prepared, approved!);
    expect(imported.records.map((r) => r.amount), [25, 10]);
    expect(imported.detectedBalance, 1035);
    expect(tester.takeException(), isNull);
  });
}
