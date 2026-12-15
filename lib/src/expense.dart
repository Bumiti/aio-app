import 'package:material_ui/material_ui.dart';

enum ExpenseCategory {
  food('Ăn uống bên ngoài', Icons.restaurant_rounded, Color(0xffab552e)),
  coffee('Cà phê – đồ uống', Icons.local_cafe_rounded, Color(0xff81542e)),
  transport('Đi lại – xăng xe', Icons.two_wheeler_rounded, Color(0xff3a6f9c)),
  home('Nhà cửa – hóa đơn', Icons.home_rounded, Color(0xff21745e)),
  leisure('Giải trí – hẹn hò', Icons.favorite_rounded, Color(0xff9e4a73)),
  health('Sức khỏe – thể thao', Icons.favorite_border, Color(0xff914a5b)),
  groceries(
    'Đi chợ – nấu ăn',
    Icons.shopping_basket_outlined,
    Color(0xff3d7752),
  ),
  gifts('Quà – hiếu hỉ', Icons.card_giftcard, Color(0xff915476)),
  shopping('Mua sắm', Icons.shopping_bag_outlined, Color(0xff5b58a0)),
  other('Khác', Icons.more_horiz_rounded, Color(0xff666771));

  const ExpenseCategory(this.label, this.icon, this.color);
  final String label;
  final IconData icon;
  final Color color;
}

enum ExpenseBook {
  bumiti('Bumiti'),
  baby('Em bé');

  const ExpenseBook(this.label);
  final String label;
}

class Expense {
  const Expense({
    this.id,
    this.remoteId,
    this.requestId,
    required this.date,
    required this.title,
    required this.amountVnd,
    required this.category,
    this.book = ExpenseBook.bumiti,
    this.shared = false,
    this.note = '',
    this.isSample = false,
  });

  final int? id;
  final String? remoteId;
  final String? requestId;
  final DateTime date;
  final String title;
  final int amountVnd;
  final ExpenseCategory category;
  final ExpenseBook book;
  final bool shared;
  final String note;
  final bool isSample;

  factory Expense.fromRow(Map<String, Object?> row) => Expense(
    id: row['id'] as int?,
    date: DateTime.parse(row['date'] as String),
    title: row['title'] as String,
    amountVnd: row['amount_vnd'] as int,
    category: ExpenseCategory.values.byName(row['category'] as String),
    book: ExpenseBook.values.byName(row['book'] as String? ?? 'bumiti'),
    shared: row['is_shared'] == 1,
    note: row['note'] as String,
    isSample: row['is_sample'] == 1,
  );

  Map<String, Object?> toRow() => {
    'date': dateKey(date),
    'title': title,
    'amount_vnd': amountVnd,
    'category': category.name,
    'book': book.name,
    'is_shared': shared ? 1 : 0,
    'note': note,
    'is_sample': isSample ? 1 : 0,
  };
}

String twoDigits(int value) => value.toString().padLeft(2, '0');
String dateKey(DateTime date) =>
    '${date.year}-${twoDigits(date.month)}-${twoDigits(date.day)}';
String dateLabel(DateTime date) =>
    '${twoDigits(date.day)}/${twoDigits(date.month)}/${date.year}';
String monthLabel(DateTime date) => '${twoDigits(date.month)}/${date.year}';
String weekdayLabel(DateTime date) =>
    date.weekday == DateTime.sunday ? 'Chủ nhật' : 'Thứ ${date.weekday + 1}';

String groupDigits(int amount) {
  final digits = amount.toString();
  final grouped = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) grouped.write('.');
    grouped.write(digits[i]);
  }
  return grouped.toString();
}

String vnd(int amount) => '${groupDigits(amount)} ₫';

const maxAmountVnd = 9999999999;

int? parseThousands(String input) {
  final match = RegExp(r'^([0-9]{1,7})(?:,([0-9]{1,3}))?$')
      .firstMatch(input.trim().replaceFirst('.', ','));
  if (match == null) return null;
  final whole = int.parse(match[1]!);
  final fraction = int.parse((match[2] ?? '').padRight(3, '0'));
  final amount = whole * 1000 + fraction;
  return amount > 0 && amount <= maxAmountVnd ? amount : null;
}

String asThousands(int amount) {
  final remainder = amount % 1000;
  if (remainder == 0) return (amount ~/ 1000).toString();
  final fraction = remainder
      .toString()
      .padLeft(3, '0')
      .replaceFirst(RegExp(r'0+$'), '');
  return '${amount ~/ 1000},$fraction';
}
