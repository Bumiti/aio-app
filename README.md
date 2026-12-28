# All in one · Sổ chi tiêu gia đình

App Flutter quản lý chi tiêu cá nhân. Home có nút nhập nhanh, lịch tuần và tháng, liên kết người yêu hoặc nhóm bạn, đồng hồ và thời tiết. Mỗi người tự chọn khoản muốn chia sẻ.

[Tải APK Android 2.1.3](https://github.com/Bumiti/aio-app/releases/download/v2.1.3/All-in-one-Android-2.1.3.apk) · [Mở bản web trên iPhone](https://aio-app-ix00.onrender.com/) · [Quy ước giao diện và kiểm thử](docs/design-system.md) · [Backlog trước khi mở công khai](BACKLOG.md)

- Khi thêm khoản chi, nhập **25** để lưu **25.000 ₫**, hoặc **25,5** để lưu **25.500 ₫**. App lưu số tiền theo đồng Việt Nam. Cờ **Chi chung** đánh dấu khoản chung và tổng tháng vẫn tính cả khoản.
- Ngày mặc định là hôm nay. Thứ và tháng được tính tự động từ ngày.
- Đăng nhập trên Android, iOS hoặc web. Từ máy chủ 2.0.1, mỗi người có sổ và danh mục riêng. Guest không tham gia liên kết.
- Trong **Cài đặt**, bật hoặc tắt giao diện tối và đổi màu chủ đạo. Mở **Danh mục** trên Home để quản lý nhãn, biểu tượng và màu.
- Bản Android/iOS có kho mật khẩu trên thiết bị, tải MP3 từ URL trực tiếp, nhập MP3 và phát tệp đã lưu. Video YouTube được hỗ trợ có thể tải dưới dạng MP3 hoặc MP4 qua máy chủ. Bản web gửi tệp tới mục Tải về của trình duyệt.
- Xem [khởi tạo tài khoản và quản trị All in one](TAI-KHOAN.md) và [cấu hình backend](CAU-HINH-DB.md).

## Bản 2.1.3

Bỏ giới hạn 50 MB khi nhập MP3 có sẵn trên máy. Tệp được đọc từng phần và lưu vào thư viện riêng của tài khoản, phụ thuộc dung lượng trống trên thiết bị. MP4 nhập từ máy vẫn giới hạn 150 MB. Tải qua máy chủ giữ giới hạn MP3 50 MB và MP4 150 MB.

## Bản 2.1.2

Sửa lỗi app văng sau khi chọn tệp MP3 lớn trên Android. App đọc từng phần 256 KB và lưu vào thư viện riêng của tài khoản. Khi đọc lỗi hoặc vượt giới hạn MP3 50 MB, MP4 150 MB, app hủy bản lưu dở và báo lỗi. Bản hotfix này không sửa lỗi 403 khi tải từ YouTube.

## Bản 2.1.1

Đăng nhập xong, thành viên vào thẳng Home. Mở **Chính sách dữ liệu dùng thử** ở màn đăng nhập để xem mục đích, thông tin được gửi và thời hạn lưu. Thống kê mặc định tắt cho người mới. Mở **Cá nhân → Dữ liệu dùng thử** để lựa chọn và xác nhận. Các lựa chọn đã lưu trên bản 2.1.0 vẫn được giữ.

## Tài khoản

- Thành viên có thể đồng ý hoặc từ chối chia sẻ [dữ liệu dùng thử](TAI-KHOAN.md#dữ-liệu-dùng-thử). Mở **Cá nhân → Dữ liệu dùng thử** để thay đổi lựa chọn hoặc xóa lịch sử dùng thử.
- Admin vào thẳng **Giám sát**. Chọn **Người dùng** hoặc **Tính năng**, đổi khoảng thời gian và chạm vào từng dòng để xem chi tiết. **Log API** mở nhật ký vận hành.

## Home

- Home hiển thị 9 tiện ích trong lưới 3×3 cố định. Nhấn **Sắp xếp** hoặc nhấn giữ một biểu tượng. Kéo tay nắm để đổi chỗ hoặc chạm vào dòng để thay tiện ích, rồi chọn **Lưu bố cục**. Mỗi tài khoản có bố cục riêng trên thiết bị. Mở **Tìm kiếm** để dùng các tiện ích còn lại.
- Chạm **Thêm liên kết** cạnh chuông để quét QR, xem mã cá nhân, mời bằng tên hoặc quản lý liên kết. Vào **Cá nhân** để mở **Cài đặt** hoặc **Đăng xuất**.
- App tự chọn máy chủ khi đăng nhập. Trên điện thoại, chỉ Admin có thể đổi địa chỉ tại **Giám sát → ⋮ → Quản trị tài khoản → Cài đặt máy chủ**.

## Sử dụng bản 2.1.3

- Mở **Uống nước**, **Ghi chú** hoặc **Việc cần làm** từ **Tìm kiếm** để dùng riêng. Vào **Liên kết → Đôi mình → Mỗi ngày bên nhau** để dùng với người yêu.
- Trong **Uống nước**, chọn giờ nhắc và mục tiêu. Chỉ bật chia sẻ cho người bạn muốn cho xem tổng hôm nay và mục tiêu. Xem [hướng dẫn chi tiết](docs/couple-trips.md).

- Mở **Thêm liên kết → Quét QR** để kết nối. Trong **Liên kết**, mở không gian đôi để xem ngày kỷ niệm và lịch hẹn, hoặc tạo chuyến đi trong nhóm bạn để ghi chi phí và xuất Excel. **Thư tay** cho phép chọn giờ giao. Mở chuông để xem lời mời và thư chưa đọc.
- Trong **Lịch**, dùng mũi tên dọc để chuyển tuần hoặc tháng, mũi tên ngang để chuyển khoảng thời gian. Chạm vào ngày âm để mở lịch âm.
- Mở **Chi tiêu** để xem các khoản gần đây. Chọn **Cá nhân → Đăng xuất** và xác nhận để thoát. Xem [hướng dẫn dùng thử và cấu hình](docs/couple-trips.md).

- Dùng **Đăng ký** để nhận mã xác minh. Với tài khoản cũ, mở **Cá nhân → Hồ sơ** để liên kết email trước khi cần đặt lại mật khẩu.
- Mở **Liên kết** và mời theo tên đăng nhập. Chọn người yêu hoặc nhóm bạn. Sau khi người kia chấp nhận, mỗi bên tự bật chia sẻ. Mặc định chỉ các khoản đánh dấu **Chi chung** sẽ hiện khi bật. Kiểm tra kỹ trước khi bật chia sẻ cả khoản riêng hoặc ghi chú, kể cả các khoản cũ.
- Chọn lặp ngày, tuần hoặc tháng trên khoản gốc. Khi đọc sổ, máy chủ bổ sung các kỳ đã đến hạn theo giờ Việt Nam. Ngày vượt độ dài tháng chuyển sang ngày cuối tháng. Đổi khoản gốc về **Không lặp** để dừng. Các kỳ đã tạo vẫn giữ nguyên. Chọn **Lưu và thêm tiếp** để nhập khoản mới cùng ngày.
- Mở **Đồng hồ** để xem giờ và đặt báo thức. Mở **Thời tiết** để xem dự báo. Chọn thành phố hoặc cấp quyền lấy vị trí. Ứng dụng dùng tọa độ làm tròn để lấy dự báo từ AccuWeather nếu đã cấu hình hoặc [Open-Meteo](https://open-meteo.com/). Trên trình duyệt, giữ trang hoạt động để nhận lời nhắc.
- Tính năng tài khoản, chia sẻ, giám sát và lặp cần API 2.0.1. Nếu app báo máy chủ cũ, sổ vẫn dùng quyền truy cập trước khi nâng cấp.

## Nhạc, tệp và ảnh

Trong **Home → Nhạc và video**, chọn **Tải MP3 / MP4** để thêm nhạc và lấy thông tin bài hát. Dùng menu của bài để đổi tên, xếp vào album hoặc gắn tệp MP3 / MP4. Khi YouTube từ chối, bạn có thể mở video chính thức hoặc nhập tệp đã có trên máy. Chỉ tải nội dung bạn có quyền lưu. Khả năng tải tùy thuộc nguồn và máy chủ.

Mở **Home → Tệp và ảnh** trong ứng dụng điện thoại để tạo thư mục con, nhập nhiều mục, xem ảnh, đổi tên, chuyển thư mục hoặc chia sẻ. Mục đã nhập là bản sao lưu riêng theo tài khoản trên thiết bị.

## Bàn giao build

Dự án được tạo với **Flutter 3.50.3 / Dart 3.14.3**. Giải nén, mở terminal tại thư mục có `pubspec.yaml`, rồi chạy:

```sh
flutter pub get
flutter analyze
flutter test
```

**Android** · Cài Android SDK 37 theo `flutter doctor -v`. Để cài thử bằng APK debug:

```sh
flutter build apk --debug
```

File APK nằm ở `build/app/outputs/flutter-apk/app-debug.apk`. Bản Dev có mã gói `com.bumiti.bumiti_expenses.dev` và cài song song với bản chính `com.bumiti.bumiti_expenses`. Nếu phát hành lên Google Play, cấu hình ký release bằng keystore riêng trước khi build AAB.

**iPhone** · Dùng macOS có Xcode và Flutter. Mở iOS Simulator nếu muốn thử trước:

```sh
flutter run
```

Để cài máy thật hoặc phát hành, mở `ios/Runner.xcworkspace` trên Xcode và chọn **Signing & Capabilities → Team** cho target Runner. Bundle ID mặc định là `com.bumiti.bumitiExpenses`. Đổi sang Bundle ID thuộc Apple Developer team của người build nếu cần, sau đó build bằng `flutter build ipa`. Ứng dụng cần máy chủ All in one để xác thực tài khoản và tải sổ.

Dockerfile đóng gói Flutter Web cùng backend để đăng nhập qua cùng tên miền. Xem [cách mở và cập nhật bản web trên iPhone](CAU-HINH-DB.md#5-dùng-all-in-one-web-trên-iphone).


## Cập nhật All in one

All in one tự kiểm tra phiên bản khi mở app. Bạn cũng có thể vào **Cài đặt → Kiểm tra cập nhật**. Android tải APK chính thức từ GitHub Releases, xác minh tệp và mở trình cài đặt để bạn bấm xác nhận. Lần đầu, Android có thể yêu cầu cấp quyền cài ứng dụng cho All in one. Bản web kiểm tra phiên bản đang triển khai và cho phép tải lại trang để cập nhật.

Khi phát hành Android, tăng cả phiên bản và build number trong pubspec.yaml. Đính kèm APK cùng chữ ký với bản đang cài. Dùng tag dạng v2.1.1 và tên APK tương ứng All-in-one-Android-2.1.1.apk trên bản phát hành chính thức. Với web, dùng tool/build-web.ps1 để nhúng phiên bản của bản dựng trước khi đóng gói.


Người đang dùng bản Android trước 1.5.0 cần tải và cài APK All in one một lần từ GitHub Releases để chuyển sang tên gói tải mới.
