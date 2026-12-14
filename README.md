# Bumiti · Sổ chi tiêu gia đình

App Flutter cho iPhone và Android. Màn hình chính hiển thị tổng chi theo tháng, phần chi chung và các khoản theo ngày. Có thể thêm, sửa, xóa và lọc khoản chi chung hoặc riêng.

- Khi thêm khoản chi, nhập **25** để lưu **25.000 ₫**, hoặc **25,5** để lưu **25.500 ₫**. App lưu số tiền theo đồng Việt Nam. Cờ **Chi chung** đánh dấu khoản chung và tổng tháng vẫn tính cả khoản.
- Ngày mặc định là hôm nay. Thứ và tháng được tính tự động từ ngày.
- Khi cài lần đầu, app nạp 7 khoản chi giả lập. Chuyển tới **tháng 12/2026** để xem 5 khoản mẫu, tổng **390.000 ₫**, hoặc **tháng 11/2026** để xem 2 khoản còn lại. Menu **Xóa dữ liệu mẫu** chỉ xóa các khoản được nạp sẵn, kể cả khoản mẫu đã sửa.
- Android/iOS lưu bằng SQLite trong vùng dữ liệu của app. Mỗi máy có sổ riêng. Bản này chưa kết nối ASP.NET Core, Neon, đăng nhập hoặc đồng bộ Google Sheets. Bản web chỉ dùng để xem thử và dữ liệu thay đổi mất khi tải lại.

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

Xem thử trên Chrome bằng `flutter run -d chrome`. Hướng dẫn cấu hình nền tảng ở [tài liệu Flutter](https://docs.flutter.dev/platform-integration).
