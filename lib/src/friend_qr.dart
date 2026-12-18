import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'aio_ui.dart';

String? decodeFriend(String? value) {
  if (value == null || !value.startsWith('aio:friend:')) return null;
  final user = value.substring(11);
  return RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_.-]{2,31}$').hasMatch(user)
      ? user
      : null;
}

class FriendQr extends StatefulWidget {
  const FriendQr(this.username, {super.key, this.scan = false});
  final String username;
  final bool scan;
  @override
  State<FriendQr> createState() => _FriendQrState();
}

class _FriendQrState extends State<FriendQr> {
  late bool scan = widget.scan;
  String? error;
  bool finished = false;
  void detect(BarcodeCapture result) {
    if (finished || !scan || !mounted) return;
    final user = decodeFriend(result.barcodes.firstOrNull?.rawValue);
    if (user == null || user.toLowerCase() == widget.username.toLowerCase()) {
      if (error == null) {
        setState(() => error = 'Hãy quét mã All in one của người khác.');
      }
      return;
    }
    finished = true;
    Navigator.pop(context, user);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Kết bạn bằng QR')),
    body: AioColumn(
      width: 460,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Mã của tôi')),
              ButtonSegment(value: true, label: Text('Quét mã')),
            ],
            selected: {scan},
            onSelectionChanged: (v) => setState(() {
              scan = v.first;
              error = null;
            }),
          ),
          const SizedBox(height: 24),
          if (scan) ...[
            AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: MobileScanner(
                  onDetect: detect,
                  errorBuilder: (context, error) => const AioStateView(
                    'Không mở được camera',
                    detail: 'Cho phép dùng camera hoặc nhập tên đăng nhập trong Liên kết.',
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              error ?? 'Đưa mã bạn bè vào khung. Bạn sẽ xác nhận trước khi gửi lời mời.',
              textAlign: TextAlign.center,
            ),
          ] else ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  children: [
                    Text(
                      widget.username,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 16),
                    AspectRatio(
                      aspectRatio: 1,
                      child: QrImageView(
                        data: 'aio:friend:${widget.username}',
                        backgroundColor: Colors.white,
                        padding: const EdgeInsets.all(18),
                        semanticsLabel: 'Mã kết bạn của ${widget.username}',
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Mã này chỉ chứa tên đăng nhập của bạn.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
