part of 'usage_sharing.dart';

typedef UsageChoice = ({UsageMode mode, String region, bool erase});

/// Read-only before sign-in. Only account settings can return a saved choice.
class UsagePolicyPage extends StatefulWidget {
  const UsagePolicyPage({super.key, this.region = '', this.mode});
  final String region;
  final UsageMode? mode;
  @override
  State<UsagePolicyPage> createState() => _UsagePolicyPageState();
}

class _UsagePolicyPageState extends State<UsagePolicyPage> {
  late final region = TextEditingController(text: widget.region);
  late UsageMode mode = widget.mode ?? UsageMode.off;
  bool locating = false;
  String? error;
  @override
  void dispose() {
    region.dispose();
    super.dispose();
  }

  Future<void> locate() async {
    setState(() {
      locating = true;
      error = null;
    });
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (!mounted) return;
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        throw const FormatException();
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 12),
        ),
      );
      if (!mounted) return;
      final value = await _channel
          .invokeMethod<String>('region', {
            'latitude': p.latitude,
            'longitude': p.longitude,
          })
          .timeout(const Duration(seconds: 8));
      if (value == null || value.trim().isEmpty || value.length > 64) {
        throw const FormatException();
      }
      if (mounted) region.text = value;
    } catch (_) {
      if (mounted) error = 'Bạn có thể nhập tỉnh/thành hoặc để trống.';
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  void choose({bool erase = false}) => Navigator.pop<UsageChoice>(context, (
    mode: erase ? UsageMode.off : mode,
    region: !erase && mode == UsageMode.detailed ? region.text.trim() : '',
    erase: erase,
  ));
  Future<void> erase() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: const Text('Xóa lịch sử dùng thử?'),
        content: const Text(
          'Tắt thống kê trên máy này và xóa lịch sử chi tiết của tài khoản trên máy chủ. Tổng lượt mở đã gộp, dữ liệu trong các tiện ích và lựa chọn trên máy khác vẫn giữ nguyên.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Xóa lịch sử'),
          ),
        ],
      ),
    );
    if (mounted && sure == true) choose(erase: true);
  }

  static const options = [
    (
      UsageMode.off,
      'Tắt thống kê',
      'Không gửi lượt mở tiện ích. Bạn vẫn dùng được mọi tính năng.',
    ),
    (
      UsageMode.counts,
      'Chỉ đếm lượt mở',
      'Máy chủ cộng lượt mở theo tiện ích và giờ. Bộ đếm không lưu tên tài khoản, thiết bị hay vị trí.',
    ),
    (
      UsageMode.detailed,
      'Chia sẻ chi tiết',
      'Admin xem được tài khoản, tên tiện ích, thời điểm mở, loại máy, hệ điều hành, mã quốc gia nếu có và tỉnh/thành bạn chọn.',
    ),
  ];

  Widget option(BuildContext context, (UsageMode, String, String) item) {
    final editable = widget.mode != null;
    final selected = editable && mode == item.$1;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: AioStyle.card,
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: Semantics(
        checked: editable ? selected : null,
        inMutuallyExclusiveGroup: editable,
        child: InkWell(
          borderRadius: AioStyle.card,
          onTap: !editable || locating
              ? null
              : () => setState(() => mode = item.$1),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (editable) ...[
                  Icon(
                    selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    color: selected ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.$2, style: theme.textTheme.titleSmall),
                      const SizedBox(height: 5),
                      Text(item.$3, style: theme.textTheme.bodyMedium),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editable = widget.mode != null;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Dữ liệu dùng thử'),
        ),
      ),
      body: AioColumn(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: AioStyle.content,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AioSummary(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.privacy_tip_outlined,
                        color: Colors.white,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Vì sao ứng dụng cần thống kê?',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Để cải thiện phần mềm, nhóm phát triển dùng số lượt mở để ưu tiên nâng cấp tiện ích được dùng nhiều. Thông tin thiết bị giúp chọn dòng máy cần kiểm thử.',
                        style: TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Chia sẻ là tự nguyện. Thống kê mặc định tắt cho người mới. Admin có thể xem báo cáo trong 30 ngày.',
              ),
              AioSection(
                editable ? 'Lựa chọn trên thiết bị này' : 'Các mức chia sẻ',
              ),
              for (final item in options) option(context, item),
              if (editable && mode == UsageMode.detailed) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: region,
                  enabled: !locating,
                  maxLength: 64,
                  decoration: const InputDecoration(
                    labelText: 'Tỉnh/thành (tùy chọn)',
                    hintText: 'Ví dụ, Đà Nẵng',
                    counterText: '',
                  ),
                ),
                if (_android) ...[
                  TextButton.icon(
                    onPressed: locating ? null : locate,
                    icon: const Icon(Icons.my_location_outlined),
                    label: Text(
                      locating ? 'Đang tìm…' : 'Điền từ vị trí gần đúng',
                    ),
                  ),
                  const Text(
                    'Chỉ khi bạn nhấn, Android mới tra cứu khu vực. Báo cáo chỉ nhận tên tỉnh/thành bạn lưu.',
                  ),
                ],
                if (error != null) Text(error!),
              ],
              if (editable) ...[
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: locating ? null : () => choose(),
                  child: Text(switch (mode) {
                    UsageMode.off => 'Lưu và tắt thống kê',
                    UsageMode.counts => 'Đồng ý chỉ đếm lượt mở',
                    UsageMode.detailed => 'Đồng ý chia sẻ chi tiết',
                  }),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Hủy thay đổi'),
                ),
              ] else
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Sau khi đăng nhập, mở Dữ liệu dùng thử trong mục Cá nhân để chọn. Đăng nhập không tự bật thống kê.',
                  ),
                ),
              const AioSection('Chính sách dữ liệu dùng thử'),
              const Card(
                child: Column(
                  children: [
                    _PolicyNote(
                      'Báo cáo gồm những gì?',
                      'Mỗi lần vào Home hoặc mở một tiện ích có hỗ trợ thống kê được tính là một lượt. Báo cáo không chứa nội dung ghi chú, số tiền, tệp, mật khẩu hay tọa độ.',
                    ),
                    _PolicyNote(
                      'Ai xem được thông tin?',
                      'Admin xem số liệu để cải thiện All in one. Chỉ khi bạn chọn chia sẻ chi tiết, Admin mới thấy lịch sử lượt mở theo tài khoản. Android có thể gửi hãng, mẫu máy, phiên bản hệ điều hành và mã quốc gia của mạng di động. Tỉnh/thành do bạn quyết định.',
                    ),
                    _PolicyNote(
                      'Thống kê được lưu bao lâu?',
                      'Báo cáo hiển thị tối đa 30 ngày. Máy chủ dọn các bản ghi cũ mỗi giờ khi hoạt động và khi khởi động lại. Tùy chọn của bạn được lưu riêng theo tài khoản, máy chủ và thiết bị.',
                    ),
                    _PolicyNote(
                      'Làm sao để dừng và xóa?',
                      'Vào Cá nhân, mở Dữ liệu dùng thử, chọn Tắt thống kê rồi lưu. Bạn cũng có thể xóa lịch sử chi tiết trên máy chủ. Không thể tách lượt của một người khỏi tổng đã gộp. Nếu dùng nhiều máy, hãy kiểm tra lựa chọn trên từng máy.',
                    ),
                    _PolicyNote(
                      'Khi tắt, app vẫn ghi gì?',
                      'Máy chủ vẫn xử lý yêu cầu để vận hành app. Nhật ký kỹ thuật hiển thị tối đa 500 yêu cầu gần nhất, gồm tài khoản nếu xác định được, thời gian, loại yêu cầu, mẫu đường dẫn, mã phản hồi và thời lượng. Nhật ký này nằm trong bộ nhớ và mất khi tiến trình khởi động lại.',
                    ),
                  ],
                ),
              ),
              if (editable)
                TextButton(
                  onPressed: locating ? null : erase,
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                  ),
                  child: const Text('Tắt và xóa lịch sử dùng thử'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PolicyNote extends StatelessWidget {
  const _PolicyNote(this.heading, this.description);
  final String heading, description;
  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: Text(heading),
    expandedCrossAxisAlignment: CrossAxisAlignment.start,
    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    children: [Text(description)],
  );
}
