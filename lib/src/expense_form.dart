import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import 'aio_entrance.dart';
import 'aio_ui.dart';
import 'expense.dart';
import 'expense_amount_field.dart';
import 'tily_theme.dart';

class ExpenseForm extends StatefulWidget {
  const ExpenseForm({
    super.key,
    this.expense,
    this.initialDate,
    this.initialBook = ExpenseBook.bumiti,
    this.personalBook = false,
    this.canShare = false,
    this.cloud = false,
    this.categories = ExpenseCategory.values,
    required this.onSave,
  });

  final Expense? expense;
  final DateTime? initialDate;
  final ExpenseBook initialBook;
  final bool personalBook, canShare, cloud;
  final List<ExpenseCategory> categories;
  final Future<void> Function(Expense) onSave;

  @override
  State<ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<ExpenseForm> {
  var _form = GlobalKey<FormState>();
  late final TextEditingController _amount;
  late final TextEditingController _title;
  late final TextEditingController _note;
  late DateTime _date;
  late bool _shared;
  late ExpenseBook _book;
  var _requestId = const Uuid().v4();
  ExpenseCategory? _category;
  bool _saving = false;
  bool _confirming = false;
  bool _submitted = false;
  String? _saveError;
  final _amountFocus = FocusNode();
  final _titleFocus = FocusNode();
  final _categoryFocus = FocusNode();
  final _categoryAnchor = GlobalKey();
  late DateTime _initialDate;
  DateTime? _saved;
  late String _repeat = widget.expense?.recurrence ?? 'none';

  bool get _changed {
    final original = widget.expense;
    return _repeat != (original?.recurrence ?? 'none') ||
        _amount.text !=
            (original == null ? '' : asThousands(original.amountVnd)) ||
        _title.text != (original?.title ?? '') ||
        _note.text != (original?.note ?? '') ||
        _category != original?.category ||
        _date != _initialDate ||
        _shared != (original?.shared ?? false) ||
        _book != (original?.book ?? widget.initialBook);
  }

  Future<void> _leave() async {
    if (_saving || _confirming || !mounted) return;
    if (!_changed) {
      Navigator.pop(context, _saved);
      return;
    }
    _confirming = true;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      final discard = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Bỏ thay đổi?'),
          content: const Text('Khoản chi đang nhập chưa được lưu.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Nhập tiếp'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(dialog).colorScheme.error,
              ),
              child: const Text('Bỏ thay đổi'),
            ),
          ],
        ),
      );
      if (discard == true && mounted) Navigator.pop(context, _saved);
    } finally {
      _confirming = false;
    }
  }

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
    _initialDate = _date;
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
    _amountFocus.dispose();
    _titleFocus.dispose();
    _categoryFocus.dispose();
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
    if (mounted && date != null) {
      setState(() {
        _date = date;
        _saveError = null;
      });
    }
  }

  Future<void> _save({bool again = false}) async {
    if (_saving || _confirming) return;
    if (!_submitted) setState(() => _submitted = true);
    if (!_form.currentState!.validate()) {
      final target = parseThousands(_amount.text) == null
          ? _amountFocus
          : _title.text.trim().isEmpty
          ? _titleFocus
          : _categoryFocus;
      target.requestFocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final anchor = target == _categoryFocus
            ? _categoryAnchor.currentContext
            : target.context;
        if (anchor != null) Scrollable.ensureVisible(anchor, alignment: .2);
      });
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _saveError = null;
    });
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
        shared: (!widget.personalBook || widget.canShare) && _shared,
        recurrence: _repeat,
        note: _note.text.trim(),
        isSample: widget.expense?.isSample ?? false,
      );
      await widget.onSave(expense);
      if (!mounted) return;
      if (!again) {
        Navigator.of(context).pop(expense.date);
        return;
      }
      _amount.clear();
      _title.clear();
      _note.clear();
      setState(() {
        _form = GlobalKey<FormState>();
        _requestId = const Uuid().v4();
        _saved = _initialDate = _date;
        _shared = false;
        _submitted = false;
        _category = null;
        _repeat = 'none';
        _saving = false;
        _book = widget.initialBook;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _amountFocus.requestFocus();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã lưu. Nhập khoản tiếp theo nhé.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = error is FormatException
            ? error.message
            : 'Chưa lưu được khoản chi. Bạn thử lại nhé.';
      });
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
    final changed = _changed;
    return PopScope<DateTime>(
      canPop: !_saving && !changed && _saved == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(editing ? 'Sửa khoản chi' : 'Thêm khoản chi'),
        ),
        body: AioColumn(
          width: 580,
          child: AioEntrance(
            child: LayoutBuilder(
              builder: (context, box) {
                final tiny = box.maxHeight < 220;
                final submit = _submitButton(context);
                final fields = SingleChildScrollView(
                  padding: AioStyle.content,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: Form(
                    key: _form,
                    autovalidateMode: _submitted
                        ? AutovalidateMode.onUserInteraction
                        : AutovalidateMode.disabled,
                    onChanged: () {
                      if (changed != _changed || _saveError != null) {
                        setState(() => _saveError = null);
                      }
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [..._fields(categories), if (tiny) submit],
                    ),
                  ),
                );
                if (tiny) return fields;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: fields),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: submit,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _submitButton(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_saveError != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Semantics(
            liveRegion: true,
            child: Text(
              _saveError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ),
      FilledButton.icon(
        onPressed: _saving ? null : _save,
        icon: _saving
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.check_rounded),
        label: Text(_saving ? 'Đang lưu…' : 'Lưu khoản chi'),
      ),
      if (widget.expense == null &&
          MediaQuery.viewInsetsOf(context).bottom == 0)
        TextButton.icon(
          onPressed: _saving ? null : () => _save(again: true),
          icon: const Icon(Icons.add),
          label: const Text('Lưu và thêm tiếp'),
        ),
    ],
  );

  List<Widget> _fields(List<ExpenseCategory> categories) => [
    ExpenseAmountField(
      controller: _amount,
      focus: _amountFocus,
      enabled: !_saving,
    ),
    const SizedBox(height: 16),
    TextFormField(
      controller: _title,
      focusNode: _titleFocus,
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
      validator: (input) =>
          (input ?? '').trim().isEmpty ? 'Nhập nội dung khoản chi.' : null,
    ),
    const SizedBox(height: 16),
    KeyedSubtree(
      key: _categoryAnchor,
      child: DropdownButtonFormField<ExpenseCategory>(
        focusNode: _categoryFocus,
        key: const ValueKey('category'),
        initialValue: _category,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Danh mục'),
        items: [
          for (final category in categories)
            DropdownMenuItem(
              value: category,
              child: Row(
                children: [
                  AioIcon(category.icon, color: category.color, size: 32),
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
        validator: (value) => value == null ? 'Chọn nhóm chi tiêu.' : null,
      ),
    ),
    const SizedBox(height: 16),
    OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.all(16),
      ),
      onPressed: _saving ? null : _pickDate,
      icon: const Icon(Icons.calendar_today_outlined),
      label: Text('${weekdayLabel(_date)}, ${dateLabel(_date)}'),
    ),
    if (widget.cloud) ...[
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(
        initialValue: _repeat,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Lặp lại'),
        items: [
          for (final option in repeatLabels.entries)
            DropdownMenuItem(value: option.key, child: Text(option.value)),
        ],
        onChanged: _saving ? null : (v) => setState(() => _repeat = v!),
      ),
      if (_repeat != 'none')
        const Text(
          'Tính từ ngày đã chọn, kể cả các kỳ đã qua. Sửa khoản gốc để dừng lặp.',
        ),
    ],
    if (!widget.personalBook) ...[
      const SizedBox(height: 16),
      DropdownButtonFormField<ExpenseBook>(
        initialValue: _book,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Sổ chi tiêu'),
        items: [
          for (final book in ExpenseBook.values)
            DropdownMenuItem(value: book, child: Text(book.label)),
        ],
        onChanged: _saving ? null : (book) => setState(() => _book = book!),
      ),
    ],
    if (!widget.personalBook || widget.canShare) ...[
      const SizedBox(height: 8),
      SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        title: const Text(
          'Chi chung',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          widget.canShare
              ? 'Hiện trong các liên kết đã bật chia sẻ chi tiêu.'
              : 'Khoản chi chung của hai người',
        ),
        value: _shared,
        onChanged: _saving
            ? null
            : (value) => setState(() {
                _shared = value;
                _saveError = null;
              }),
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
      decoration: const InputDecoration(labelText: 'Ghi chú (không bắt buộc)'),
    ),
  ];
}
