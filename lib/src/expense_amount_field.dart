import 'package:material_ui/material_ui.dart';

import 'expense.dart';

class ExpenseAmountField extends StatelessWidget {
  const ExpenseAmountField({
    super.key,
    required this.controller,
    required this.focus,
    required this.enabled,
  });
  final TextEditingController controller;
  final FocusNode focus;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) {
        final amount = parseThousands(value.text);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const ValueKey('amount'),
              controller: controller,
              focusNode: focus,
              readOnly: !enabled,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.next,
              style: theme.textTheme.headlineMedium,
              decoration: InputDecoration(
                labelText: 'Số tiền (nghìn đồng)',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                hintText: '0',
                suffixText: 'k',
                helper: Semantics(
                  liveRegion: true,
                  child: Text(
                    amount == null
                        ? 'Nhập 25,5 cho 25.500 ₫'
                        : 'Sẽ ghi ${vnd(amount)}',
                    style: amount == null
                        ? theme.textTheme.bodySmall
                        : theme.textTheme.titleSmall!.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                  ),
                ),
                helperMaxLines: 3,
                errorMaxLines: 3,
              ),
              validator: (input) => parseThousands(input ?? '') == null
                  ? 'Nhập số tiền hợp lệ và lớn hơn 0.'
                  : null,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final preset in const [20, 30, 50, 100])
                  ChoiceChip(
                    key: ValueKey('amount-$preset'),
                    selected: amount == preset * 1000,
                    label: Text('${preset}k'),
                    tooltip: 'Đặt số tiền ${vnd(preset * 1000)}',
                    showCheckmark: false,
                    onSelected: !enabled
                        ? null
                        : (_) {
                            final text = preset.toString();
                            controller.value = TextEditingValue(
                              text: text,
                              selection: TextSelection.collapsed(
                                offset: text.length,
                              ),
                            );
                          },
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}
