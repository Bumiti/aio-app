import 'dart:typed_data';

import 'package:excel/excel.dart';

class TripSplit {
  TripSplit(this.trip) {
    for (final Map bill in trip['items']) {
      final int amount = bill['amount'];
      final List people = bill['participants'];
      final String payer = bill['payer'];
      names[payer] = bill['paidBy'];
      total += amount;
      paid[payer] = (paid[payer] ?? 0) + amount;
      for (int i = 0; i < people.length; i++) {
        final String id = people[i];
        names[id] = bill['names'][i];
        final share =
            amount ~/ people.length + (i < amount % people.length ? 1 : 0);
        owed[id] = (owed[id] ?? 0) + share;
        portions.add((
          bill['title'] as String,
          bill['names'][i] as String,
          share,
        ));
      }
    }
    final balances = {for (final id in names.keys) id: balance(id)};
    final debtors = names.keys.where((id) => balances[id]! < 0).toList();
    final creditors = names.keys.where((id) => balances[id]! > 0).toList();
    int i = 0;
    for (final id in debtors) {
      while (balances[id]! < 0) {
        final to = creditors[i];
        final amount = (-balances[id]!).clamp(0, balances[to]!);
        payments.add((names[id]!, names[to]!, amount));
        balances[id] = balances[id]! + amount;
        balances[to] = balances[to]! - amount;
        if (balances[to] == 0) i++;
      }
    }
  }
  final Map trip;
  final paid = <String, int>{}, owed = <String, int>{};
  final names = <String, String>{};
  int total = 0;
  int balance(String id) => (paid[id] ?? 0) - (owed[id] ?? 0);
  final payments = <(String, String, int)>[],
      portions = <(String, String, int)>[];

  Uint8List workbook() {
    final book = Excel.createExcel();
    book.rename('Sheet1', 'Khoản chi');
    void row(String sheet, List<Object> values, {bool header = false}) {
      final tab = book[sheet];
      tab.appendRow([
        for (final v in values)
          v is int ? IntCellValue(v) : TextCellValue(v.toString()),
      ]);
      if (header) {
        for (int i = 0; i < values.length; i++) {
          tab.setColumnWidth(i, i == 1 || i >= 4 ? 35 : 22);
          tab
              .cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0))
              .cellStyle = CellStyle(
            bold: true,
            fontColorHex: ExcelColor.white,
            backgroundColorHex: ExcelColor.fromHexString('#115945'),
          );
        }
      }
    }

    row('Khoản chi', [
      'Ngày',
      'Nội dung',
      'Số tiền (₫)',
      'Người trả',
      'Chia cho',
      'Ghi chú',
    ], header: true);
    for (final Map b in trip['items']) {
      row('Khoản chi', [
        b['day'],
        b['title'],
        b['amount'],
        b['paidBy'],
        (b['names'] as List).join(', '),
        b['note'],
      ]);
    }
    row('Khoản chi', [trip['day'], trip['title'], total, 'Tổng cộng']);
    row('Từng phần', [
      'Nội dung',
      'Người tham gia',
      'Phần chia (₫)',
    ], header: true);
    for (final (title, name, amount) in portions) {
      row('Từng phần', [title, name, amount]);
    }
    row('Tổng hợp', [
      'Thành viên',
      'Đã trả (₫)',
      'Phần chia (₫)',
      'Còn nhận (₫)',
    ], header: true);
    for (final id in names.keys) {
      row('Tổng hợp', [names[id]!, paid[id] ?? 0, owed[id] ?? 0, balance(id)]);
    }
    row('Chuyển tiền', [
      'Người chuyển',
      'Người nhận',
      'Số tiền (₫)',
    ], header: true);
    for (final (from, to, amount) in payments) {
      row('Chuyển tiền', [from, to, amount]);
    }
    return Uint8List.fromList(book.encode()!);
  }
}
