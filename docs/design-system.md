# All in one · Quy ước giao diện

Ưu tiên thao tác trên điện thoại. Người dùng có thể ghi một khoản từ Home, xem lại theo ngày và chỉnh ngay khi nhập sai. Mỗi màn chỉ nên có một hành động chính nổi bật.

## Thành phần

| Nhu cầu | Cách dùng |
| --- | --- |
| Màu và kiểu chữ | `tilyTheme` trong `lib/src/tily_theme.dart`. Dùng `Theme.of(context).textTheme` và `colorScheme`. |
| Bố cục | `AioColumn` giới hạn chiều rộng 680. Form thường ở 400–600. Lề ngang 16 và chừa vùng an toàn. |
| Phân nhóm | `AioSection` và `Card`. Dùng một thẻ cho các tùy chọn cùng nhóm. |
| Biểu tượng | `AioIcon` tự điều chỉnh tương phản, có nhãn kế bên. Icon thao tác đơn lẻ cần tooltip. |
| Tiền | `vnd()` hiển thị tiền đồng. Dùng `AioSummary` và `AioTotal` cho tổng chính. Nhập 25,5 tương ứng 25.500 ₫. |
| Tải và lỗi | `AioLoading` cho lần đầu. `AioStateView` có hướng dẫn khi rỗng hoặc nút thử lại khi đọc thất bại. Giữ dữ liệu cũ và báo rõ khi làm mới thất bại. |
| Chuyển động | `AioEntrance` 320 ms. Dấu mũi tên lúc đăng nhập 540 ms. Tôn trọng chế độ giảm chuyển động. |

Be Vietnam Pro được đóng gói cục bộ với trọng lượng 400, 500, 600, 700. Dùng cỡ 12–13 cho thông tin phụ, 14–16 cho nội dung, 16–20 cho tiêu đề nhóm và trang, 24–32 cho điểm nhấn. Theo thang khoảng cách 4, 8, 12, 16, 20, 24, 32. Bán kính ô nhập 12, thẻ 16, khối tổng quan 24. Nút chính tối thiểu 52, vùng chạm mục tiêu 48. Giữ đủ 7 cột lịch trên màn hẹp và cung cấp nhãn đọc ngày, số tiền.

Dùng sáu màu chủ đạo ở `tilyPalette` và hai chế độ sáng, tối. Ưu tiên cặp màu có cùng vai trò như `primary` và `onPrimary`. Chữ nút, nhãn lọc cần đạt tương phản 4,5 trên 1. Màu danh mục do người dùng chọn được giữ trong dữ liệu. Icon đổi độ sáng khi cần.

## Điều hướng và quyền

- Thanh dưới chỉ có ở Home, Tìm kiếm và Cá nhân. Tìm kiếm hỗ trợ tiếng Việt không dấu.
- Chi tiêu dùng hai lựa chọn Danh sách và Lịch. Mở menu bên phải để đổi sổ và xem cài đặt. Luôn cho phép quay về trang trước.
- Từ Home, chạm vào khoản gần đây để sửa. Nút mắt ẩn số tiền và danh sách gần đây trong phiên ở Home. Đây là tuỳ chọn hiển thị, quyền truy cập vẫn do phiên và API quyết định.
- Guest dùng sổ cá nhân, không hiện tên sổ gia đình hay chi chung. Quản trị chỉ hiện cho quản trị viên. Kho mật khẩu chỉ có trên nền tảng hỗ trợ.
- Dữ liệu rỗng khác với lỗi kết nối. Tránh hiện số 0 khi chưa đọc được dữ liệu.

## Kiểm tra trước khi duyệt

Chạy từ thư mục ứng dụng với Flutter và Dart trong PATH.

```powershell
flutter pub get
flutter analyze --no-pub
flutter test --no-pub --dart-define=AIO_PREVIEW=true
dart tool/ui_preview.dart
```

Mở `build/ui-preview/index.html`. Trang này đóng gói ảnh PNG từ Flutter widget test vào một tệp duy nhất. Dùng phím mũi tên hoặc danh sách để đổi màn hình. Dữ liệu và người dùng trong ảnh do test tạo. Một số màn con được chụp độc lập nên nút quay lại phụ thuộc cách mở.

- [ ] So sánh sáng và tối ở 390 × 844, màn hẹp 320 × 640 với chữ 150%. Xem nhãn lọc được chọn, chữ trên nền màu, cắt dòng và khoảng chạm.
- [ ] Thử nhập tiền, lưu, sửa, xóa, chuyển tháng, đổi ngày, đổi sổ và xem kết quả lọc.
- [ ] Thử trên thiết bị có bàn phím, thanh hệ thống và thao tác quay lại. Kiểm tra xoay ngang, chế độ giảm chuyển động, mạng chậm, mất mạng và khôi phục.
- [ ] Kiểm tra đăng nhập, đăng xuất, đổi người dùng, Guest, quyền quản trị và khóa kho khi app vào nền.
- [ ] Dùng thiết bị để kiểm tra chọn thư mục, phát nhạc, clipboard, tải tệp và ứng dụng web trên Safari. Widget test chỉ kiểm tra phần giao diện của các luồng dùng plugin.
- [ ] Ghi nhận theo mẫu “Chi tiêu · Sáng · 320 px · Khi chọn sổ … · Mong muốn …”. Tách build Dev và bản phát hành.
