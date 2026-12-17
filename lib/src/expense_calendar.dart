import 'package:material_ui/material_ui.dart';

import 'expense.dart';
import 'tily_theme.dart';

class ExpenseCalendar extends StatelessWidget {
  const ExpenseCalendar({
    super.key,
    required this.month,
    required this.selected,
    required this.totals,
    required this.onSelect,
    required this.onMonth,
    required this.onToday,
    required this.onChooseMonth,
  });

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
                  tooltip: 'Tháng trước',
                  onPressed: first.year == 2000 && first.month == 1
                      ? null
                      : () => onMonth(-1),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: TextButton(
                    onPressed: onChooseMonth,
                    child: Text('Tháng ${monthLabel(first)}'),
                  ),
                ),
                IconButton(
                  tooltip: 'Tháng sau',
                  onPressed: first.year == 2100 && first.month == 12
                      ? null
                      : () => onMonth(1),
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
            for (var week = 0; week * 7 < offset + days; week++)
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
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: onToday,
                child: const Text('Hôm nay'),
              ),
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
    if (number < 1 || number > numberOfDays) return SizedBox(height: height);
    final date = DateTime(first.year, first.month, number);
    final today = DateUtils.isSameDay(date, DateTime.now());
    final active = DateUtils.isSameDay(date, selected);
    final total = totals[date];
    return Semantics(
      key: ValueKey('calendar-${dateKey(date)}'),
      button: true,
      selected: active,
      label:
          '${dateLabel(date)}${total == null ? '' : ', đã chi ${vnd(total)}'}',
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
                    '$number',
                    style: TextStyle(
                      color: active ? colors.onPrimary : colors.onSurface,
                      fontWeight: active ? FontWeight.bold : FontWeight.normal,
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
