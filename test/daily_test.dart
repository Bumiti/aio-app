import 'dart:async';

import 'package:bumiti_expenses/src/daily_page.dart';
import 'package:bumiti_expenses/src/expense.dart';
import 'package:bumiti_expenses/src/tily_account.dart';
import 'package:bumiti_expenses/src/tily_theme.dart';
import 'package:bumiti_expenses/src/water_reminders.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _DailyClient extends TiLyAccountClient {
  Completer<Map<String, dynamic>>? loading;
  final cards = <Map<String, dynamic>>[];
  bool fail = false;
  int writes = 0;
  String? scope;
  @override
  Future<Map<String, dynamic>> daily(
    String path, {
    String? circle,
    String method = 'GET',
    Map<String, dynamic>? body,
  }) async {
    scope = circle;
    if (loading != null) return loading!.future;
    if (method == 'PUT') {
      writes++;
      if (fail) throw const TiLyAccountError(500);
      if (path.endsWith('/done')) {
        cards.first['done'] = body!['done'];
      } else {
        cards.add({
          ...body!,
          'id': path.split('/').last,
          'done': false,
          'changed': dateKey(DateTime.now()),
          'mine': true,
          'revision': 1,
        });
      }
    }
    if (method == 'DELETE') cards.clear();
    return {'cards': cards};
  }
}

void main() {
  testWidgets('A late notebook response cannot replace another account', (
    tester,
  ) async {
    final first = _DailyClient()..loading = Completer<Map<String, dynamic>>();
    final second = _DailyClient();
    Widget screen(String id, _DailyClient client) => MaterialApp(
      home: DailyPage(
        TiLySession(TiLyUser(id, id, 'member', true), client),
        DailyKind.notes,
      ),
    );
    await tester.pumpWidget(screen('An', first));
    await tester.pumpWidget(screen('Minh', second));
    await tester.pumpAndSettle();
    first.loading!.complete({
      'cards': [
        {
          'text': 'Riêng của An',
          'mine': true,
          'done': false,
          'changed': '2026-12-19',
        },
      ],
    });
    await tester.pumpAndSettle();
    expect(find.text('Riêng của An'), findsNothing);
    expect(find.text('Chưa có ghi chú'), findsOneWidget);
  });
  test('Water reminder slots stay inside the chosen window', () {
    const plan = WaterSchedule(enabled: true, start: 7, end: 18, interval: 3);
    expect(WaterSchedule.from(plan.toJson()).hours, [7, 10, 13, 16]);
    expect(const WaterSchedule().hours, isEmpty);
    expect(
      const WaterSchedule(enabled: true, start: 20, end: 8).valid,
      isFalse,
    );
    expect(const WaterSchedule(enabled: true, interval: 0).hours, isEmpty);
  });
  test('Goal pauses every slot until tomorrow, undo restores today', () {
    const plan = WaterSchedule(enabled: true);
    final paused = plan.slots(10, true);
    expect(paused.length, inInclusiveRange(7, 48));
    expect(paused.every((s) => !s.repeat && s.offset > 0), isTrue);
    expect(paused.first, (offset: 1, hour: 8, repeat: false));
    final active = plan.slots(10, false);
    expect(active.where((s) => s.offset == 0).map((s) => s.hour), [
      12,
      14,
      16,
      18,
      20,
    ]);
    expect(active.every((s) => s.repeat), isTrue);
  });
  for (final shared in [false, true]) {
    testWidgets(
      shared
          ? 'Shared task stays in selected couple and can be completed'
          : 'Private note retries after error and can be searched and deleted',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 640);
        addTearDown(tester.view.reset);
        final client = _DailyClient();
        final session = TiLySession(
          const TiLyUser('a', 'An', 'member', true),
          client,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: tilyTheme(tilyDefaultAccent, Brightness.light),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(1.5)),
              child: child!,
            ),
            home: DailyPage(
              session,
              shared ? DailyKind.tasks : DailyKind.notes,
              circle: shared ? {'id': 'abc', 'name': 'Hai đứa'} : null,
            ),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> tap(String label) async {
          final f = find.text(label).last;
          await tester.ensureVisible(f);
          await tester.pumpAndSettle();
          await tester.tap(f);
          await tester.pumpAndSettle();
        }

        await tap(shared ? 'Thêm việc' : 'Thêm ghi chú');
        const text = 'Đón mẹ';
        await tester.enterText(find.byType(TextFormField).last, text);
        await tester.pumpAndSettle();
        if (!shared) {
          client.fail = true;
          await tap('Lưu');
          expect(find.text(text), findsOneWidget);
          expect(client.cards, isEmpty);
          client.fail = false;
        }
        await tap('Lưu');
        expect(client.scope, shared ? 'abc' : null);
        expect(client.cards, hasLength(1));
        expect(client.writes, shared ? 1 : 2);
        if (shared) {
          await tester.tap(find.byType(Checkbox));
          await tester.pumpAndSettle();
          expect(find.text('Đã xong 1/1'), findsOneWidget);
          await tester.tap(find.byTooltip('Ngày sau'));
          await tester.pumpAndSettle();
          expect(find.byType(Checkbox), findsNothing);
        } else {
          await tester.enterText(find.byType(TextFormField), 'don me');
          await tester.pumpAndSettle();
          expect(find.text(text), findsOneWidget);
          await tester.tap(find.byTooltip('Tùy chọn'));
          await tester.pumpAndSettle();
          await tap('Xóa');
          await tap('Xóa');
          expect(client.cards, isEmpty);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
