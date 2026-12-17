import 'package:material_ui/material_ui.dart';

import 'aio_ui.dart';
import 'tily_account.dart';

class TiLyFiles extends StatelessWidget {
  const TiLyFiles({super.key, required this.user});
  final TiLyUser user;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Tệp và ảnh')),
    body: const AioColumn(
      child: SingleChildScrollView(
        child: AioStateView(
          'Tệp và ảnh trên thiết bị',
          icon: Icons.folder_open_outlined,
          detail: 'Mở ứng dụng All in one trên điện thoại để quản lý thư mục của bạn.',
        ),
      ),
    ),
  );
}
