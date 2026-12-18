import 'package:bumiti_expenses/src/trip_split.dart';
import 'package:bumiti_expenses/src/friend_qr.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vnlunar/vnlunar.dart';

void main() {
  test('Chia số tiền lẻ, người trả có thể không tham gia', () {
    final split = TripSplit({
      'day': '2026-02-17',
      'title': 'Đà Lạt',
      'items': [
        {
          'day': '2026-02-17',
          'title': '=1+2',
          'note': 'Một đêm',
          'payer': 'a',
          'paidBy': 'An',
          'participants': ['a', 'b', 'c'],
          'names': ['An', 'Bình', 'Chi'],
          'amount': 10001,
        },
        {
          'day': '2026-02-17',
          'title': 'Trà',
          'note': '',
          'payer': 'c',
          'paidBy': 'Chi',
          'participants': ['b'],
          'names': ['Bình'],
          'amount': 4000,
        },
      ],
    });
    expect(split.total, 14001);
    expect(split.owed, {'a': 3334, 'b': 7334, 'c': 3333});
    expect(split.payments, [('Bình', 'An', 6667), ('Bình', 'Chi', 667)]);
    final book = Excel.decodeBytes(split.workbook());
    expect(
      book.tables.keys,
      unorderedEquals(['Khoản chi', 'Từng phần', 'Tổng hợp', 'Chuyển tiền']),
    );
    final entries = book['Khoản chi'].rows;
    expect(entries[1][1]!.value, isA<TextCellValue>());
    expect(entries[1][1]!.value.toString(), '=1+2');
    expect(entries.last[2]!.value, IntCellValue(14001));
  });
  test('Chỉ nhận mã kết bạn của ứng dụng', () {
    expect(decodeFriend('aio:friend:LyLy'), 'LyLy');
    for (final s in [
      null,
      'https://example.com',
      'aio:friend:',
      'aio:friend:abc/def',
      'aio:friend:abc?x=1',
    ]) {
      expect(decodeFriend(s), isNull);
    }
  });
  test('Mùng một Tết 2026', () {
    final lunar = Lunar(createdFromSolar: true, date: DateTime(2026, 2, 17));
    expect((lunar.day, lunar.month), (1, 1));
  });
}
