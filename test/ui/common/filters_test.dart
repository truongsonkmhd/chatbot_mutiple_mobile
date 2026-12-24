import 'package:chatbot_mutiple_mobile/app/theme.dart';
import 'package:chatbot_mutiple_mobile/ui/analytics/report_cards.dart';
import 'package:chatbot_mutiple_mobile/ui/common/filters.dart';
import 'package:chatbot_mutiple_mobile/ui/common/initials.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('chữ trên ảnh đại diện', () {
    for (final (name, shown) in [
      ('Nguyễn Thảo Vy', 'NV'),
      ('  an  ', 'A'),
      ('Đỗ (Zalo)', 'Đ'),
      ('Người số 5', 'N5'),
      ('Lan 🌸', 'L'),
      ('0900 000 001', ''),
      ('+84900000001', ''),
      ('🌸', ''),
      ('', ''),
    ]) {
      expect(Initials.of(name), shown, reason: name);
    }
  });

  testWidgets('nút lọc: chọn, bỏ lọc, đóng mà không chọn', (tester) async {
    final semantics = tester.ensureSemantics();
    final picked = <int?>[];
    int? value;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => FilterButton<int?>(
              label: 'Mức',
              value: value,
              choices: const [(null, 'Mọi mức'), (1, 'Cao'), (2, 'Thấp')],
              onSelected: (choice) => setState(() {
                value = choice;
                picked.add(choice);
              }),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    expect(find.bySemanticsLabel('Mức: Mọi mức'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await tap(find.text('Mọi mức'));
    expect(
      tester
          .widget<ListTile>(find.widgetWithText(ListTile, 'Mọi mức'))
          .selected,
      isTrue,
    );
    await tap(find.widgetWithText(ListTile, 'Cao'));
    expect(find.bySemanticsLabel('Mức: Cao'), findsOneWidget);
    await tap(find.text('Cao'));
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(picked, [1]);
    await tap(find.text('Cao'));
    await tap(find.widgetWithText(ListTile, 'Mọi mức'));
    expect(picked, [1, null]);
    semantics.dispose();
  });

  testWidgets('ô số: không hàng nào hụt chỗ', (tester) async {
    Future<List<double>> widths(int count) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 400,
              child: SingleChildScrollView(
                child: TileGrid(
                  key: ValueKey(count),
                  minWidth: 150,
                  maxColumns: 3,
                  children: [for (var i = 0; i < count; i++) Text('ô $i')],
                ),
              ),
            ),
          ),
        ),
      );
      return [
        for (var i = 0; i < count; i++) tester.getSize(find.text('ô $i')).width,
      ];
    }

    final odd = await widths(5);
    expect(odd.first, 400);
    expect(odd.skip(1).every((width) => width < 200), isTrue);
    final even = await widths(4);
    expect(even.every((width) => width < 200), isTrue);
  });
}
