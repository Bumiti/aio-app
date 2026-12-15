# TiLy · Sổ chi tiêu gia đình

App Flutter cho iPhone và Android. Xem tổng theo tháng hoặc chạm ngày trên tab **Lịch** để xem các khoản hôm đó. Lọc theo sổ **Bumiti / Em bé** và theo chi chung hoặc riêng. Menu bên có lối tắt, thanh dưới chuyển giữa Chi tiêu, Lịch và Cài đặt.

- Khi thêm khoản chi, nhập **25** để lưu **25.000 ₫**, hoặc **25,5** để lưu **25.500 ₫**. App lưu số tiền theo đồng Việt Nam. Cờ **Chi chung** đánh dấu khoản chung và tổng tháng vẫn tính cả khoản.
- Ngày mặc định là hôm nay. Thứ và tháng được tính tự động từ ngày.
- Khi cài lần đầu, app nạp 7 khoản chi giả lập. Chuyển tới **tháng 12/2026** để xem 5 khoản mẫu, tổng **390.000 ₫**, hoặc **tháng 11/2026** để xem 2 khoản còn lại. Menu **Xóa dữ liệu mẫu** chỉ xóa các khoản được nạp sẵn, kể cả khoản mẫu đã sửa.
- Android/iOS lưu bằng SQLite khi dùng sổ trên thiết bị. Muốn dùng chung dữ liệu, kết nối sổ gia đình qua ASP.NET Core và PostgreSQL trong Cài đặt.
- Bản web chạy ở địa chỉ gốc của API trên Render. Mở link, nhập mã gia đình rồi dùng cùng dữ liệu với Android. Trên iPhone có thể thêm Bumiti vào màn hình chính từ Safari.
- Backend, cách nhập dữ liệu gốc và đồng bộ báo cáo sang Sheets có trong [hướng dẫn cấu hình](CAU-HINH-DB.md). Xem [khởi tạo tài khoản và quản trị TiLy](TAI-KHOAN-TILY.md) cho bản 1.2.

## Bàn giao build

Dự án được tạo với **Flutter 3.50.3 / Dart 3.14.3**. Giải nén, mở terminal tại thư mục có `pubspec.yaml`, rồi chạy:

```sh
flutter pub get
flutter analyze
flutter test
```

**Android** · Cài Android SDK theo `flutter doctor -v`. Để cài thử bằng APK debug:

```sh
flutter build apk --debug
```

File APK nằm ở `build/app/outputs/flutter-apk/app-debug.apk`. Tên package là `com.bumiti.bumiti_expenses`. Nếu phát hành lên Google Play, cấu hình ký release bằng keystore riêng trước khi build AAB.

**iPhone** · Dùng macOS có Xcode và Flutter. Mở iOS Simulator nếu muốn thử trước:

```sh
flutter run
```

Để cài máy thật hoặc phát hành, mở `ios/Runner.xcworkspace` trên Xcode và chọn **Signing & Capabilities → Team** cho target Runner. Bundle ID mặc định là `com.bumiti.bumitiExpenses`. Đổi sang Bundle ID thuộc Apple Developer team của người build nếu cần, sau đó build bằng `flutter build ipa`. Không cần tài khoản Render, Neon hoặc Google Sheets để chạy bản này.

Có thể thêm `--dart-define=SEED_SAMPLE_DATA=false` vào lệnh build/run nếu muốn cài mới với sổ trống. Tùy chọn chỉ áp dụng khi SQLite được tạo lần đầu.

Xem thử giao diện với dữ liệu giả lập trên Chrome bằng `flutter run -d chrome`. Dockerfile đóng gói bản Flutter Web đã build cùng backend. Xem [cách mở và cập nhật bản web trên iPhone](CAU-HINH-DB.md#5-dùng-tily-web-trên-iphone).
