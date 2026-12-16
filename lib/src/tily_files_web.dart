import 'package:material_ui/material_ui.dart';

import 'tily_account.dart';

class TiLyFiles extends StatelessWidget {
  const TiLyFiles({super.key, required this.user});
  final TiLyUser user;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Tệp và ảnh')),
    body: const Center(
      child: Padding(
        padding: EdgeInsets.all(20),
        child: Text(
          'Mở ứng dụng All in one trên điện thoại để dùng thư mục tệp và ảnh trên thiết bị.',
        ),
      ),
    ),
  );
}
