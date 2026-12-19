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

- Thành viên và Guest có thanh dưới gồm Home, Tìm kiếm và Cá nhân. Tìm kiếm hỗ trợ tiếng Việt không dấu.
- Admin mở thẳng Giám sát, với Người dùng, Tính năng và Log API. Không khởi tạo sổ cá nhân ở màn này. Đưa quản trị tài khoản, cấu hình máy chủ và đăng xuất vào menu quản trị. Kiểm tra cả đổi kỳ thống kê và mở lịch sử theo từng đối tượng.
- Chi tiêu dùng hai lựa chọn Danh sách và Lịch. Mở menu bên phải để đổi sổ và xem cài đặt. Luôn cho phép quay về trang trước.
- Home giữ tổng tháng và nút ghi nhanh. Nút mắt ẩn số tiền trong phiên. Cạnh tên chỉ có Thêm liên kết và Thông báo. Guest chỉ thấy chuông. Quét QR nằm trong Thêm liên kết. Thanh dưới có Home, Tìm kiếm và Cá nhân. Vào Cá nhân để mở Cài đặt hoặc xác nhận đăng xuất.
- Home không cuộn. Lưới 3×3 luôn có chín tiện ích theo quyền của tài khoản. Dùng Sắp xếp hoặc nhấn giữ một ô để đổi thứ tự, thay tiện ích và khôi phục mặc định. Lưu bố cục riêng theo máy chủ và tài khoản trên thiết bị. Tìm kiếm vẫn mở được các mục chưa ghim.
- Màn đăng nhập dùng máy chủ mặc định hoặc địa chỉ đã được Admin đặt trên thiết bị. Chỉ Admin được đổi địa chỉ ở màn Quản trị trên điện thoại.
- Guest dùng sổ cá nhân, không hiện tên sổ gia đình hay chi chung. Quản trị chỉ hiện cho quản trị viên. Kho mật khẩu chỉ có trên nền tảng hỗ trợ.
- Dữ liệu rỗng khác với lỗi kết nối. Tránh hiện số 0 khi chưa đọc được dữ liệu.

## Kiểm tra luồng chi tiêu

Trước khi đổi giao diện, ghi rõ người dùng muốn làm gì, điểm nào dễ sai, dữ liệu nào quyết định kết quả và cách tái hiện. Kiểm tra cả thao tác hủy, thao tác lặp và lỗi mạng. Gắn mỗi lỗi tìm được với một ca kiểm thử có thể chạy lại.

| Tình huống | Hành vi cần giữ | Nơi kiểm tra |
| --- | --- | --- |
| Nhập 25,5 hoặc chọn mức 50k | Hiển thị 25.500 ₫ hoặc 50.000 ₫ ngay dưới ô nhập. Chọn mức tiền sẽ thay giá trị hiện có. | `ExpenseAmountField` |
| Quay lại khi đang sửa | Hỏi trước khi bỏ dữ liệu đã thay đổi. Nếu đã sửa về giá trị ban đầu thì đóng thẳng. Giữ dữ liệu trong form khi lưu lỗi. | `ExpenseForm` |
| Gõ từ khóa, chọn nhiều danh mục | Tìm không dấu trong nội dung, ghi chú và tên danh mục. Các từ cùng phải khớp, các danh mục được chọn theo phép hợp. Chỉ áp dụng khi bấm nút xác nhận. | `expense_filter_sheet.dart` |
| Đọc thanh tỷ trọng | Mẫu số là tổng tháng theo sổ, chi chung hoặc riêng và từ khóa, trước khi thu hẹp theo danh mục. Mỗi dòng hiển thị cả số khoản và tiền. Tổng ở chân bảng gồm các danh mục đã chọn. | `ExpenseLedger.select` |
| Chuyển danh sách sang lịch | Cùng một kết quả cho tổng, số khoản, ngày có dấu chấm, nhãn đọc ngày và từng dòng. Màn lịch chỉ liệt kê ngày đã chọn. | `ExpenseResults` |
| Đọc sổ ở Home rồi mở Chi tiêu | Dùng chung `ExpenseFeed` trong phiên. Dữ liệu dưới 30 giây được dùng lại khi mở sổ. Chạm nút làm mới ở Home hoặc kéo danh sách trong Chi tiêu. Sau khi ghi, tải lại và bỏ qua kết quả cũ đến trễ. | `expense_feed.dart` |
| Đăng xuất hoặc đổi người | Hủy trạng thái cũ. Không lưu bản nháp hay chỉ mục tìm kiếm vào bộ nhớ lâu dài. Quyền xem và sửa vẫn do API kiểm tra. | `test/expense_experience_test.dart` |

## Kiểm tra trước khi duyệt

Chạy từ thư mục ứng dụng với Flutter và Dart trong PATH.

```powershell
flutter pub get
flutter analyze --no-pub
flutter test --no-pub --dart-define=AIO_PREVIEW=true
dart tool/ui_preview.dart
```

Trên Windows đã có dependency, chạy `./tool/check-ui.ps1` để kiểm tra code, chạy test và tạo trang duyệt khi tất cả đều qua. Có thể truyền `-Flutter` kèm đường dẫn đến `flutter.bat`.

Mở `build/ui-preview/index.html`. Trang này đóng gói ảnh PNG từ Flutter widget test vào một tệp duy nhất. Dùng phím mũi tên hoặc danh sách để đổi màn hình. Dữ liệu và người dùng trong ảnh do test tạo. Một số màn con được chụp độc lập nên nút quay lại phụ thuộc cách mở.

- [ ] So sánh sáng và tối ở 390 × 844, màn hẹp 320 × 640 với chữ 150%. Xem nhãn lọc được chọn, chữ trên nền màu, cắt dòng và khoảng chạm.
- [ ] Thử nhập tiền, lưu, sửa, xóa, chuyển tháng, đổi ngày, đổi sổ và xem kết quả lọc.
- [ ] Thử trên thiết bị có bàn phím, thanh hệ thống và thao tác quay lại. Kiểm tra xoay ngang, chế độ giảm chuyển động, mạng chậm, mất mạng và khôi phục.
- [ ] Kiểm tra đăng nhập, đăng xuất, đổi người dùng, Guest, quyền quản trị và khóa kho khi app vào nền.
- [ ] Dùng thiết bị để kiểm tra chọn thư mục, phát nhạc, clipboard, tải tệp và ứng dụng web trên Safari. Widget test chỉ kiểm tra phần giao diện của các luồng dùng plugin.
- [ ] Ghi nhận theo mẫu “Chi tiêu · Sáng · 320 px · Khi chọn sổ … · Mong muốn …”. Tách build Dev và bản phát hành.
