import 'package:material_ui/material_ui.dart';

import 'package:vnlunar/vnlunar.dart';

import 'expense.dart';
import 'tily_theme.dart';

class ExpenseCalendar extends StatelessWidget {
  const ExpenseCalendar({
    super.key,
    required this.month,
    this.weekly = false,
    this.onWeekly,
    this.onWeek,
    required this.selected,
    required this.totals,
    required this.onSelect,
    required this.onMonth,
    required this.onToday,
    required this.onChooseMonth,
  });

  final bool weekly;
  final ValueChanged<DateTime>? onWeek;
  final ValueChanged<bool>? onWeekly;
  final DateTime month;
  final DateTime selected;
  final Map<DateTime, int> totals;
  final ValueChanged<DateTime> onSelect;
  final ValueChanged<int> onMonth;
  final VoidCallback onToday;
  final VoidCallback onChooseMonth;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month);
    final days = DateUtils.getDaysInMonth(first.year, first.month);
    final offset = first.weekday - 1;
    final start = (selected.day - 1 + offset) ~/ 7;
    DateTime shift(int n) =>
        DateTime(selected.year, selected.month, selected.day + n * 7);
    void move(int n) => weekly ? (onWeek ?? onSelect)(shift(n)) : onMonth(n);
    final monday = DateTime(
      selected.year,
      selected.month,
      selected.day - selected.weekday + 1,
    );
    final sunday = DateTime(monday.year, monday.month, monday.day + 6);
    final lunar = Lunar(createdFromSolar: true, date: selected);
    final colors = Theme.of(context).colorScheme;
    final dayHeight = MediaQuery.textScalerOf(context).scale(14) > 22
        ? 58.0
        : 48.0;
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colors.surfaceContainerLowest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: weekly ? 'Tuần trước' : 'Tháng trước',
                  onPressed:
                      (weekly
                          ? shift(-1).year < 2000
                          : first.year == 2000 && first.month == 1)
                      ? null
                      : () => move(-1),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: TextButton(
                    onPressed: onChooseMonth,
                    child: Text(
                      weekly
                          ? '${monday.day}/${monday.month} – ${sunday.day}/${sunday.month}'
                          : 'Tháng ${monthLabel(first)}',
                    ),
                  ),
                ),
                IconButton(
                  tooltip: weekly ? 'Tuần sau' : 'Tháng sau',
                  onPressed:
                      (weekly
                          ? shift(1).year > 2100
                          : first.year == 2100 && first.month == 12)
                      ? null
                      : () => move(1),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            Row(
              children: [
                for (final label in ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'])
                  Expanded(
                    child: Center(
                      child: Text(
                        label,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            for (
              var week = weekly ? start : 0;
              weekly ? week == start : week * 7 < offset + days;
              week++
            )
              Row(
                children: [
                  for (var weekday = 0; weekday < 7; weekday++)
                    Expanded(
                      child: _day(
                        first,
                        week * 7 + weekday - offset + 1,
                        days,
                        colors,
                        dayHeight,
                      ),
                    ),
                ],
              ),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () async {
                      final date = await showModalBottomSheet<DateTime>(
                        context: context,
                        isScrollControlled: true,
                        useSafeArea: true,
                        showDragHandle: true,
                        builder: (_) => _LunarPicker(selected),
                      );
                      if (context.mounted && date != null) onSelect(date);
                    },
                    child: Text(
                      'Âm ${lunar.day}/${lunar.month}${lunar.leapMonth == true ? ' nhuận' : ''}',
                    ),
                  ),
                ),
                IconButton(
                  onPressed: onWeekly == null ? null : () => onWeekly!(!weekly),
                  tooltip: weekly ? 'Mở lịch tháng' : 'Thu về tuần',
                  icon: Icon(
                    weekly
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.keyboard_arrow_up_rounded,
                  ),
                ),
                Expanded(
                  child: TextButton(
                    onPressed: onToday,
                    child: const Text('Hôm nay'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _day(
    DateTime first,
    int number,
    int numberOfDays,
    ColorScheme colors,
    double height,
  ) {
    if (!weekly && (number < 1 || number > numberOfDays)) {
      return SizedBox(height: height);
    }
    final date = DateTime(first.year, first.month, number);
    if (date.year < 2000 || date.year > 2100) return SizedBox(height: height);
    final today = DateUtils.isSameDay(date, DateTime.now());
    final active = DateUtils.isSameDay(date, selected);
    final total = totals[date];
    final lunar = Lunar(createdFromSolar: true, date: date);
    return Semantics(
      key: ValueKey('calendar-${dateKey(date)}'),
      button: true,
      selected: active,
      label:
          '${dateLabel(date)}, âm lịch ${lunar.day}/${lunar.month}${total == null ? '' : ', đã chi ${vnd(total)}'}',
      excludeSemantics: true,
      onTap: () => onSelect(date),
      child: InkWell(
        onTap: () => onSelect(date),
        borderRadius: AioStyle.field,
        child: Container(
          height: height,
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            borderRadius: AioStyle.field,
            border: today && !active ? Border.all(color: colors.primary) : null,
            color: active ? colors.primary : Colors.transparent,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${date.day}',
                    style: TextStyle(
                      color: active ? colors.onPrimary : colors.onSurface,
                      fontWeight: active ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ),
              ),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    lunar.day == 1 ? '1/${lunar.month}' : '${lunar.day}',
                    style: TextStyle(
                      fontSize: 10,
                      color: active
                          ? colors.onPrimary
                          : lunar.day == 1
                          ? colors.primary
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              if (total != null)
                Icon(
                  Icons.circle,
                  size: 5,
                  color: active ? colors.onPrimary : colors.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LunarPicker extends StatefulWidget {
  const _LunarPicker(this.selected);
  final DateTime selected;
  @override
  State<_LunarPicker> createState() => _LunarPickerState();
}

class _LunarPickerState extends State<_LunarPicker> {
  late DateTime cursor = widget.selected;
  Lunar lunar(DateTime date) => Lunar(createdFromSolar: true, date: date);
  @override
  Widget build(BuildContext context) {
    final month = lunar(cursor);
    DateTime at(int day) =>
        DateTime(cursor.year, cursor.month, cursor.day - month.day + day);
    final offset = at(1).weekday - 1;
    final length = lunar(at(30)).day == 1 ? 29 : 30;
    final height = MediaQuery.textScalerOf(context).scale(30) + 24;
    final colors = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Lịch âm', style: Theme.of(context).textTheme.titleLarge),
            Row(
              children: [
                IconButton(
                  tooltip: 'Tháng âm trước',
                  onPressed: at(0).year < 2000
                      ? null
                      : () => setState(() => cursor = at(0)),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    'Tháng ${month.month}${month.leapMonth == true ? " nhuận" : ""} năm ${month.year}',
                    textAlign: TextAlign.center,
                  ),
                ),
                IconButton(
                  tooltip: 'Tháng âm sau',
                  onPressed: at(length + 1).year > 2100
                      ? null
                      : () => setState(() => cursor = at(length + 1)),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            const Text(
              'Số nhỏ bên dưới là ngày dương lịch.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                for (final label in ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'])
                  Expanded(child: Center(child: Text(label))),
              ],
            ),
            for (int start = 1 - offset; start <= length; start += 7)
              Row(
                children: [
                  for (int i = start; i < start + 7; i++)
                    Expanded(
                      child: Builder(
                        builder: (_) {
                          final d = at(i);
                          if (i < 1 ||
                              i > length ||
                              d.year < 2000 ||
                              d.year > 2100) {
                            return SizedBox(height: height);
                          }
                          final active = DateUtils.isSameDay(
                            d,
                            widget.selected,
                          );
                          return Material(
                            color: active ? colors.primary : Colors.transparent,
                            borderRadius: AioStyle.field,
                            child: InkWell(
                              onTap: () => Navigator.pop(context, d),
                              borderRadius: AioStyle.field,
                              child: SizedBox(
                                height: height,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      '$i',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: active
                                            ? colors.onPrimary
                                            : colors.onSurface,
                                      ),
                                    ),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        i == 1 || d.day == 1
                                            ? '${d.day}/${d.month}'
                                            : '${d.day}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: active
                                              ? colors.onPrimary
                                              : colors.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
