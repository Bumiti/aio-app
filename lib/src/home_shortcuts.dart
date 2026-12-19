part of 'aio_home.dart';

const _homeSize = 9;

List<_Tool> _pinned(Iterable<_Tool> tools, List<String> order) {
  final allowed = {
    for (final tool in tools)
      if (tool != _Tool.admin) tool.name: tool,
  };
  return <_Tool>{
    for (final name in order)
      if (allowed.containsKey(name)) allowed[name]!,
    ...allowed.values,
  }.take(_homeSize).toList();
}

class _ShortcutEditor extends StatefulWidget {
  const _ShortcutEditor({
    required this.initial,
    required this.available,
    required this.save,
  });
  final List<_Tool> initial, available;
  final Future<void> Function(List<_Tool>) save;
  @override
  State<_ShortcutEditor> createState() => _ShortcutEditorState();
}

class _ShortcutEditorState extends State<_ShortcutEditor> {
  late List<_Tool> items = List.of(widget.initial);
  bool saving = false;
  String? error;
  Future<void> replace(int index) async {
    final old = items[index];
    final choice = await showModalBottomSheet<_Tool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          children: [
            Text(
              'Thay “${old.label}” bằng',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            for (final tool in widget.available.where(
              (t) => !items.contains(t),
            ))
              ListTile(
                leading: AioIcon(tool.icon, color: tool.color),
                title: Text(tool.label),
                onTap: () => Navigator.pop(context, tool),
              ),
          ],
        ),
      ),
    );
    if (mounted && choice != null) setState(() => items[index] = choice);
  }

  Future<void> save() async {
    if (saving) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.save(items);
      if (mounted) Navigator.pop(context, List.of(items));
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = 'Chưa lưu được bố cục. Hãy thử lại.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Sắp xếp tiện ích'),
        ),
        actions: [
          IconButton(
            tooltip: 'Khôi phục mặc định',
            onPressed: saving
                ? null
                : () => setState(() => items = _pinned(widget.available, [])),
            icon: const Icon(Icons.restore_rounded),
          ),
        ],
      ),
      body: AioColumn(
        child: Column(
          children: [
            Expanded(
              child: AbsorbPointer(
                absorbing: saving,
                child: ReorderableListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  header: const Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: Text(
                      'Kéo tay nắm để đổi vị trí. Chạm một tiện ích để thay bằng mục khác.',
                    ),
                  ),
                  buildDefaultDragHandles: false,
                  itemCount: items.length,
                  onReorderItem: (from, to) => setState(() {
                    final tool = items.removeAt(from);
                    items.insert(to, tool);
                  }),
                  itemBuilder: (_, i) {
                    final tool = items[i];
                    return Card(
                      key: ValueKey(tool.name),
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        contentPadding: const EdgeInsets.only(
                          left: 12,
                          right: 4,
                        ),
                        leading: AioIcon(
                          tool.icon,
                          color: tool.color,
                          size: 40,
                        ),
                        title: Text(tool.label),
                        onTap: () => replace(i),
                        trailing: ReorderableDragStartListener(
                          index: i,
                          child: Tooltip(
                            message: 'Di chuyển ${tool.label}',
                            child: const SizedBox.square(
                              dimension: 48,
                              child: Icon(Icons.drag_handle_rounded),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: saving ? null : save,
                  child: Text(saving ? 'Đang lưu…' : 'Lưu bố cục'),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _HomeGrid extends StatelessWidget {
  const _HomeGrid(this.items, this.open, this.edit);
  final List<_Tool> items;
  final ValueChanged<_Tool> open;
  final VoidCallback edit;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: LayoutBuilder(
        builder: (context, box) {
          final height = box.maxHeight / 3;
          final side = (height * .49).clamp(24.0, 54.0);
          final gap = height < 78 ? 2.0 : 7.0;
          final style = Theme.of(context).textTheme.labelMedium;
          return Column(
            children: [
              for (var row = 0; row < 3; row++)
                Expanded(
                  child: Row(
                    children: [
                      for (final tool in items.skip(row * 3).take(3))
                        Expanded(
                          child: InkWell(
                            key: ValueKey('home-${tool.name}'),
                            borderRadius: AioStyle.card,
                            onTap: () => open(tool),
                            onLongPress: edit,
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox.square(
                                    dimension: side,
                                    child: FittedBox(
                                      child: AioIcon(
                                        tool.icon,
                                        color: tool.color,
                                        size: 48,
                                      ),
                                    ),
                                  ),
                                  SizedBox(height: gap),
                                  ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxHeight: (height - side - gap - 2)
                                          .clamp(1, 55),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                      ),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          tool.label,
                                          style: style,
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}
