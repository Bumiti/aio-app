import 'package:material_ui/material_ui.dart';

import 'tily_theme.dart';

class ExpenseCategory {
  static const iconChoices = <String, (String, IconData)>{
    'label': ('Nhãn', Icons.label_outline),
    'food': ('Ăn uống', Icons.restaurant_rounded),
    'coffee': ('Cà phê', Icons.local_cafe_rounded),
    'travel': ('Đi lại', Icons.directions_car_outlined),
    'home': ('Nhà cửa', Icons.home_outlined),
    'health': ('Sức khỏe', Icons.medical_services_outlined),
    'shopping': ('Mua sắm', Icons.shopping_bag_outlined),
    'gift': ('Quà tặng', Icons.card_giftcard),
    'leisure': ('Giải trí', Icons.sports_esports_outlined),
    'education': ('Học tập', Icons.school_outlined),
    'bills': ('Hóa đơn', Icons.receipt_long_outlined),
    'pets': ('Thú cưng', Icons.pets_outlined),
  };

  static const food = ExpenseCategory(
    'food',
    'Ăn uống bên ngoài',
    Icons.restaurant_rounded,
    Color(0xffab552e),
  );
  static const coffee = ExpenseCategory(
    'coffee',
    'Cà phê – đồ uống',
    Icons.local_cafe_rounded,
    Color(0xff81542e),
  );
  static const transport = ExpenseCategory(
    'transport',
    'Đi lại – xăng xe',
    Icons.two_wheeler_rounded,
    Color(0xff3a6f9c),
  );
  static const home = ExpenseCategory(
    'home',
    'Nhà cửa – hóa đơn',
    Icons.home_rounded,
    Color(0xff21745e),
  );
  static const leisure = ExpenseCategory(
    'leisure',
    'Giải trí – hẹn hò',
    Icons.favorite_rounded,
    Color(0xff9e4a73),
  );
  static const health = ExpenseCategory(
    'health',
    'Sức khỏe – thể thao',
    Icons.favorite_border,
    Color(0xff914a5b),
  );
  static const groceries = ExpenseCategory(
    'groceries',
    'Đi chợ – nấu ăn',
    Icons.shopping_basket_outlined,
    Color(0xff3d7752),
  );
  static const gifts = ExpenseCategory(
    'gifts',
    'Quà – hiếu hỉ',
    Icons.card_giftcard,
    Color(0xff915476),
  );
  static const shopping = ExpenseCategory(
    'shopping',
    'Mua sắm',
    Icons.shopping_bag_outlined,
    Color(0xff5b58a0),
  );
  static const other = ExpenseCategory(
    'other',
    'Khác',
    Icons.more_horiz_rounded,
    Color(0xff666771),
  );

  const ExpenseCategory(
    this.name,
    this.label,
    this.icon,
    this.color, {
    this.archived = false,
    this.iconKey,
  });

  factory ExpenseCategory.fromJson(Map<String, dynamic> row) {
    final original = byName(row['key'] as String);
    final iconKey = row['icon'] as String?;
    return ExpenseCategory(
      original.name,
      row['label'] as String,
      iconChoices[iconKey]?.$2 ?? original.icon,
      Color(0xff000000 | int.parse(row['color'] as String, radix: 16)),
      archived: row['archived'] as bool,
      iconKey: iconChoices.containsKey(iconKey) ? iconKey : null,
    );
  }

  static const values = [
    food,
    coffee,
    transport,
    home,
    leisure,
    health,
    groceries,
    gifts,
    shopping,
    other,
  ];

  static ExpenseCategory byName(String name) => values.firstWhere(
    (category) => category.name == name,
    orElse: () => ExpenseCategory(
      name,
      'Danh mục khác',
      Icons.label_outline,
      other.color,
    ),
  );

  static List<ExpenseCategory> merge(List<ExpenseCategory> changes) => {
    for (final item in values) item.name: item,
    for (final item in changes) item.name: item,
  }.values.toList();

  final String name;
  final bool archived;
  final String? iconKey;

  Map<String, dynamic> toJson() => {
    'label': label,
    'color': colorHex(color).substring(1),
    'archived': archived,
    if (iconKey != null) 'icon': iconKey,
  };

  @override
  bool operator ==(Object other) =>
      other is ExpenseCategory && other.name == name;

  @override
  int get hashCode => name.hashCode;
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

const repeatLabels = {
  'none': 'Không lặp',
  'daily': 'Hằng ngày',
  'weekly': 'Hằng tuần',
  'monthly': 'Hằng tháng',
};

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
    this.recurrence = 'none',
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
  final String note, recurrence;
  final bool isSample;

  factory Expense.fromRow(Map<String, Object?> row) => Expense(
    id: row['id'] as int?,
    date: DateTime.parse(row['date'] as String),
    title: row['title'] as String,
    amountVnd: row['amount_vnd'] as int,
    category: ExpenseCategory.byName(row['category'] as String),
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

/// Stable order from the server within a day. Local IDs increase on insert.
List<Expense> expensesByDate(List<Expense> expenses) {
  final byDate = <DateTime, List<Expense>>{};
  for (final item in expenses) {
    (byDate[item.date] ??= []).add(item);
  }
  final days = byDate.keys.toList()..sort((a, b) => b.compareTo(a));
  for (final items in byDate.values) {
    if (items.every((e) => e.id != null)) {
      items.sort((a, b) => b.id!.compareTo(a.id!));
    }
  }
  return [for (final day in days) ...byDate[day]!];
}
