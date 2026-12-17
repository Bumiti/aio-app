import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import 'aio_entrance.dart';
import 'aio_ui.dart';
import 'expense.dart';
import 'tily_theme.dart';

class ExpenseForm extends StatefulWidget {
  const ExpenseForm({
    super.key,
    this.expense,
    this.initialDate,
    this.initialBook = ExpenseBook.bumiti,
    this.personalBook = false,
    this.categories = ExpenseCategory.values,
    required this.onSave,
  });

  final Expense? expense;
  final DateTime? initialDate;
  final ExpenseBook initialBook;
  final bool personalBook;
  final List<ExpenseCategory> categories;
  final Future<void> Function(Expense) onSave;

  @override
  State<ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<ExpenseForm> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _amount;
  late final TextEditingController _title;
  late final TextEditingController _note;
  late DateTime _date;
  late bool _shared;
  late ExpenseBook _book;
  final _requestId = const Uuid().v4();
  ExpenseCategory? _category;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final expense = widget.expense;
    _amount = TextEditingController(
      text: expense == null ? '' : asThousands(expense.amountVnd),
    );
    _title = TextEditingController(text: expense?.title ?? '');
    _note = TextEditingController(text: expense?.note ?? '');
    _date =
        expense?.date ??
        widget.initialDate ??
        DateUtils.dateOnly(DateTime.now());
    _shared = expense?.shared ?? false;
    _book = expense?.book ?? widget.initialBook;
    final original = expense?.category;
    if (original != null) {
      _category = widget.categories.firstWhere(
        (item) => item == original,
        orElse: () => original,
      );
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (mounted && date != null) setState(() => _date = date);
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      final expense = Expense(
        id: widget.expense?.id,
        remoteId: widget.expense?.remoteId,
        requestId: _requestId,
        date: _date,
        title: _title.text.trim(),
        amountVnd: parseThousands(_amount.text)!,
        category: _category!,
        book: widget.personalBook ? ExpenseBook.bumiti : _book,
        shared: !widget.personalBook && _shared,
        note: _note.text.trim(),
        isSample: widget.expense?.isSample ?? false,
      );
      await widget.onSave(expense);
      if (mounted) Navigator.of(context).pop(expense.date);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is FormatException
                ? error.message
                : 'Chưa lưu được khoản chi. Bạn thử lại nhé.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.expense != null;
    final categories = [
      ...widget.categories.where((item) => !item.archived || item == _category),
      if (_category != null && !widget.categories.contains(_category))
        _category!,
    ];
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(editing ? 'Sửa khoản chi' : 'Thêm khoản chi'),
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: AioEntrance(
                child: Form(
                  key: _form,
                  child: ListView(
                    padding: AioStyle.content,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    children: [
                      TextFormField(
                        controller: _amount,
                        readOnly: _saving,
                        key: const ValueKey('amount'),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textInputAction: TextInputAction.next,
                        style: Theme.of(context).textTheme.headlineMedium,
                        decoration: const InputDecoration(
                          labelText: 'Số tiền (nghìn đồng)',
                          floatingLabelBehavior: FloatingLabelBehavior.always,
                          hintText: '0',
                          suffixText: 'k',
                          helperText: 'Nhập 25,5 cho 25.500 ₫',
                          helperMaxLines: 3,
                          errorMaxLines: 2,
                        ),
                        validator: (input) =>
                            parseThousands(input ?? '') == null
                            ? 'Nhập số tiền hợp lệ và lớn hơn 0.'
                            : null,
                      ),
                      const SizedBox(height: 20),
                      TextFormField(
                        controller: _title,
                        readOnly: _saving,
                        key: const ValueKey('title'),
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.next,
                        maxLength: 120,
                        decoration: const InputDecoration(
                          labelText: 'Nội dung',
                          hintText: 'Ví dụ: Ăn trưa',
                          counterText: '',
                        ),
                        validator: (input) => (input ?? '').trim().isEmpty
                            ? 'Nhập nội dung khoản chi.'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<ExpenseCategory>(
                        key: const ValueKey('category'),
                        initialValue: _category,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Danh mục',
                        ),
                        items: [
                          for (final category in categories)
                            DropdownMenuItem(
                              value: category,
                              child: Row(
                                children: [
                                  AioIcon(
                                    category.icon,
                                    color: category.color,
                                    size: 32,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      category.label,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                        onChanged: _saving
                            ? null
                            : (value) => setState(() => _category = value),
                        validator: (value) =>
                            value == null ? 'Chọn nhóm chi tiêu.' : null,
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.all(16),
                        ),
                        onPressed: _saving ? null : _pickDate,
                        icon: const Icon(Icons.calendar_today_outlined),
                        label: Text(
                          '${weekdayLabel(_date)}, ${dateLabel(_date)}',
                        ),
                      ),
                      if (!widget.personalBook) ...[
                        const SizedBox(height: 16),
                        DropdownButtonFormField<ExpenseBook>(
                          initialValue: _book,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Sổ chi tiêu',
                          ),
                          items: [
                            for (final book in ExpenseBook.values)
                              DropdownMenuItem(
                                value: book,
                                child: Text(book.label),
                              ),
                          ],
                          onChanged: _saving
                              ? null
                              : (book) => setState(() => _book = book!),
                        ),
                        const SizedBox(height: 8),
                        SwitchListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                          ),
                          title: const Text(
                            'Chi chung',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text('Khoản chi chung của hai người'),
                          value: _shared,
                          onChanged: _saving
                              ? null
                              : (value) => setState(() => _shared = value),
                        ),
                      ],
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _note,
                        readOnly: _saving,
                        textCapitalization: TextCapitalization.sentences,
                        minLines: 2,
                        maxLines: 4,
                        maxLength: 500,
                        decoration: const InputDecoration(
                          labelText: 'Ghi chú (không bắt buộc)',
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _saving ? null : _save,
                        icon: const Icon(Icons.check_rounded),
                        label: Text(_saving ? 'Đang lưu…' : 'Lưu khoản chi'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
