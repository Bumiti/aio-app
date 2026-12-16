# TiLy · Sổ chi tiêu gia đình

App Flutter cho iPhone và Android. Xem tổng theo tháng hoặc chạm ngày trên tab **Lịch** để xem các khoản hôm đó. Lọc theo sổ **Bumiti / Em bé** và theo chi chung hoặc riêng. Menu bên có lối tắt, thanh dưới chuyển giữa Chi tiêu, Lịch và Cài đặt.

- Khi thêm khoản chi, nhập **25** để lưu **25.000 ₫**, hoặc **25,5** để lưu **25.500 ₫**. App lưu số tiền theo đồng Việt Nam. Cờ **Chi chung** đánh dấu khoản chung và tổng tháng vẫn tính cả khoản.
- Ngày mặc định là hôm nay. Thứ và tháng được tính tự động từ ngày.
- Đăng nhập bằng tài khoản TiLy để dùng hai sổ chi tiêu chung trên Android, iOS hoặc web.
- Trong **Cài đặt**, chọn chế độ sáng, tối hoặc theo hệ thống, và đổi màu chủ đạo. Mở **Danh mục chi tiêu** để quản lý nhãn và màu.
- Bản Android/iOS có kho mật khẩu trên thiết bị, tải MP3 từ URL trực tiếp, nhập MP3 và phát tệp đã lưu. Thư viện nhạc cũng lưu được liên kết YouTube để mở lại.
- Xem [khởi tạo tài khoản và quản trị TiLy](TAI-KHOAN-TILY.md) và [cấu hình backend](CAU-HINH-DB.md).

## Nhạc, tệp và ảnh

Trong **Cài đặt → Thư viện nhạc**, chọn **Dán liên kết** để TiLy lấy tên video, kênh và ảnh YouTube. Dùng menu của bài để đổi tên, xếp vào album hoặc gắn MP3.

Mở **Cài đặt → Tệp và ảnh** trong ứng dụng điện thoại để tạo thư mục con, nhập nhiều mục, xem ảnh, đổi tên, chuyển thư mục hoặc chia sẻ. Mục đã nhập là bản sao lưu riêng theo tài khoản trên thiết bị.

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

Để cài máy thật hoặc phát hành, mở `ios/Runner.xcworkspace` trên Xcode và chọn **Signing & Capabilities → Team** cho target Runner. Bundle ID mặc định là `com.bumiti.bumitiExpenses`. Đổi sang Bundle ID thuộc Apple Developer team của người build nếu cần, sau đó build bằng `flutter build ipa`. Ứng dụng cần máy chủ TiLy để xác thực tài khoản và tải sổ.

Dockerfile đóng gói Flutter Web cùng backend để đăng nhập qua cùng tên miền. Xem [cách mở và cập nhật bản web trên iPhone](CAU-HINH-DB.md#5-dùng-tily-web-trên-iphone).


## Cập nhật TiLy

TiLy tự kiểm tra phiên bản khi mở app. Bạn cũng có thể vào **Cài đặt → Kiểm tra cập nhật**. Android tải APK chính thức từ GitHub Releases, xác minh tệp và mở trình cài đặt để bạn bấm xác nhận. Lần đầu, Android có thể yêu cầu cấp quyền cài ứng dụng cho TiLy. Bản web kiểm tra phiên bản đang triển khai và cho phép tải lại trang để cập nhật.

Khi phát hành Android, tăng cả phiên bản và build number trong pubspec.yaml. Đính kèm APK cùng chữ ký với bản đang cài. Dùng tag dạng v1.3.2 và tên APK tương ứng TiLy-Android-1.3.2.apk trên bản phát hành chính thức. Với web, dùng tool/build-web.ps1 để nhúng phiên bản của bản dựng trước khi đóng gói.
